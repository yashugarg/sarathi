"""The coordinator: one `CoordinatorSession` per live connection (HLD §7.2-7.4, §9.2, §9.4).

It owns the prompt, the Tool registry, Card delivery, the transcript buffers, the confirm gate
and the spoken-number check. The gateway only relays; see `gateway/tools.py` for the seam.
"""

import asyncio
import logging
import uuid
from collections.abc import Callable
from dataclasses import dataclass, replace
from datetime import datetime
from typing import Any, Literal

from sarathi.coordinator.agents import default_agents
from sarathi.coordinator.gate import ConfirmGate, lexicon
from sarathi.coordinator.prompt import build_system_instruction, snapshot
from sarathi.coordinator.registry import Agent, Deadlines, ToolContext, ToolRegistry
from sarathi.domain.confirm import spoken_amounts
from sarathi.domain.money import format_inr
from sarathi.gateway.protocol import ImageAttached, UiAction
from sarathi.gateway.strings import text
from sarathi.gateway.tools import IST, AgentName, Card, Sink, ToolResult
from sarathi.i18n import load_templates
from sarathi.store.service import Store
from sarathi.voice import ToolSpec

log = logging.getLogger(__name__)


@dataclass(frozen=True)
class Timing:
    deadlines: Deadlines = Deadlines()
    confirm_wait_s: float = 1.5
    confirm_settle_s: float = 0.2


@dataclass
class _Stated:
    """Amounts a Tool result stated, and the Draft version they were a read-back of."""

    numbers: set[int]
    draft_id: str | None = None
    version: int | None = None


class Coordinator:
    """Implements `gateway.tools.ToolHost`."""

    def __init__(
        self,
        store: Store,
        agents: list[Agent] | None = None,
        *,
        now: Callable[[], datetime] = lambda: datetime.now(IST),
        timing: Timing = Timing(),
    ):
        self.store = store
        self.registry = ToolRegistry(agents or default_agents(), timing.deadlines)
        self.now = now
        self.timing = timing

    async def open_session(
        self, *, farmer_id: str, session_id: str, locale: str, mode: str
    ) -> "CoordinatorSession":
        context = await snapshot(self.store, farmer_id, locale, self.now())
        instruction = build_system_instruction(locale, context, self.registry.agents, mode)
        return CoordinatorSession(self, farmer_id, session_id, locale, instruction)


class _NoSink:
    async def card(self, card: Card) -> None: ...
    async def navigate(self, screen: str, params: dict[str, Any]) -> None: ...
    async def agent_status(self, agent: AgentName, state: Literal["working", "done"]) -> None: ...
    async def model_text(self, text: str) -> None: ...


class CoordinatorSession:
    def __init__(
        self, coord: Coordinator, farmer_id: str, session_id: str, locale: str, instruction: str
    ):
        self._c = coord
        self._farmer = farmer_id
        self._session = session_id
        self._locale = locale
        self._lex = lexicon(locale)
        self._sink: Sink = _NoSink()
        self.system_instruction = instruction
        self.specs: tuple[ToolSpec, ...] = tuple(ToolSpec(*s) for s in coord.registry.schemas())
        self.gate = ConfirmGate(
            coord.store,
            farmer_id,
            locale,
            coord.now,
            wait_s=coord.timing.confirm_wait_s,
            settle_s=coord.timing.confirm_settle_s,
        )
        self._cards: dict[str, Card] = {}  # card_id -> Card, for the tap path
        self._out = ""  # the model's output transcription this turn
        self._out_final = True
        self._stated: list[_Stated] = []
        self._photos: dict[str, str] = {}  # photo_id -> Storage path, from image.attached
        self._inflight: dict[str, asyncio.Future[Any]] = {}  # photo_id -> running diagnosis

    def _ctx(self) -> ToolContext:
        return ToolContext(
            self._farmer,
            self._session,
            self._locale,
            self._c.now(),
            self._c.store,
            self.gate,
            self._photos,
            self._inflight,
        )

    # --- session lifecycle ---

    async def start(self, sink: Sink) -> None:
        self._sink = sink
        ctx = self._ctx()
        for draft in await self._c.store.open_drafts(self._farmer, ctx.now):
            for agent in self._c.registry.agents:
                card = agent.draft_card(ctx, draft) if agent.draft_card else None
                if card is not None:
                    await self._send_card(card, resend=True)
                    break

    # --- Tools ---

    async def run(self, name: str, args: dict[str, Any]) -> dict[str, Any]:
        agent = self._c.registry.agent_of(name)
        await self._sink.agent_status(agent, "working")
        try:
            result = await self._c.registry.call(self._ctx(), name, args, self._late)
            await self._deliver(result)
        finally:
            await self._sink.agent_status(agent, "done")
        return result.for_model

    async def _late(self, result: ToolResult) -> None:
        # a write that outlived its deadline landed: the Card follows (HLD §7.4)
        await self._deliver(result)

    async def _deliver(self, result: ToolResult) -> None:
        if result.card is not None:
            await self._send_card(result.card)
        for extra in result.extra_cards:
            await self._send_card(extra)
        self._note_numbers(result)
        if result.navigate is not None:
            await self._sink.navigate(*result.navigate)
        if result.context_update:
            await self._sink.model_text(
                text("context_update", self._locale, text=result.context_update)
            )

    async def _send_card(self, card: Card, *, resend: bool = False) -> None:
        card = replace(card, card_id=card.card_id or uuid.uuid4().hex)
        self._cards[card.card_id] = card
        if card.card_type == "entry_confirm":
            # stamp before the app can show it, so a "haan" is always later than presented_at
            await self.gate.present(card.payload["draft_id"], resend=resend)
        await self._sink.card(card)

    # --- transcripts, boundaries, spoken-number check ---

    async def on_caption(self, role: Literal["farmer", "sarathi"], text: str, final: bool) -> None:
        if role == "farmer":
            self.gate.add_farmer_chunk(text, final)
            return
        if not self._out or self.gate.awaiting_readback:
            await self.gate.end_of_farmer_turn()
        self._out += (" " if self._out and self._out_final else "") + text
        self._out_final = final

    async def on_turn_complete(self) -> None:
        await self.gate.end_of_farmer_turn()
        spoken, self._out = spoken_amounts(self._out, self._lex), ""
        stated, self._stated = self._stated, []
        allowed = {n for s in stated for n in s.numbers}
        wrong = [a for a in spoken if a not in allowed]
        if not stated or not wrong:
            return
        log.warning(
            "spoken_number_mismatch",
            extra={"session_id": self._session, "metric": "spoken_number_mismatch"},
        )
        await self._sink.model_text(
            text(
                "correction",
                self._locale,
                said=", ".join(format_inr(a) for a in wrong),
                right=", ".join(format_inr(n) for n in sorted(allowed)),
            )
        )
        for s in stated:
            if s.draft_id and s.version is not None:
                await self.gate.mark_readback_failed(s.draft_id, s.version)

    def _note_numbers(self, result: ToolResult) -> None:
        numbers = result.for_model.get("numbers")
        card = result.card
        draft_id = version = None
        if card is not None and card.card_type == "entry_confirm":
            p = card.payload
            draft_id, version = p["draft_id"], p["card_version"]
            if numbers is None:  # the read-back is of the Card's own amounts
                numbers = [p["total_paise"], *(ln["amount_paise"] for ln in p["lines"])]
        if numbers:
            self._stated.append(_Stated(set(numbers), draft_id, version))

    # --- tap path ---

    async def on_ui_action(self, msg: UiAction) -> None:
        card = self._cards.get(msg.card_id)
        if card is None:
            raise LookupError(f"unknown card {msg.card_id}")
        agent = self._c.registry.action_agent(card.card_type, msg.action) or "sarathi"
        await self._sink.agent_status(agent, "working")
        try:
            result = await self._c.registry.tap(
                self._ctx(), card.card_type, msg.action, card.payload, msg, self._late
            )
            if result is None:
                raise LookupError(f"no handler for {card.card_type}.{msg.action}")
            await self._deliver(result)
        finally:
            await self._sink.agent_status(agent, "done")
        await self._sink.model_text(
            text("tapped", self._locale, action=msg.action, speak=result.for_model["speak"])
        )

    async def on_image_attached(self, msg: ImageAttached) -> None:
        """C-1: remember the photo, and have Sarathi ask stage / last spray / spread (HLD §12)."""
        if not msg.storage_path.startswith(f"uploads/{self._farmer}/"):
            log.warning(
                "photo path outside the farmer's folder", extra={"session_id": self._session}
            )
            return
        self._photos[msg.photo_id] = msg.storage_path
        tpl = load_templates(self._locale, "crop")
        hint = tpl["crop_hint"].format(crop=msg.crop_hint) if msg.crop_hint else ""
        await self._sink.model_text(
            tpl["photo_attached"].format(photo_id=msg.photo_id, crop_hint=hint)
        )

    async def on_ui_speak(self, card_id: str) -> None:
        card = self._cards.get(card_id)
        if card is None:
            raise LookupError(f"unknown card {card_id}")
        await self._sink.model_text(text("read_card", self._locale, speak=card.payload["speak"]))
