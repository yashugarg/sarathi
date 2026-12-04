"""The confirm gate (ADR-0005, HLD §9.2, §9.4): money becomes an Entry only through here.

Gate state lives on the Draft in the store (presented_at, spoken_ok_at, card_version,
readback_failed_version), so it survives a dropped connection. Only the transcript buffer and
the "which version did this Session show" map are in-process, and both are safe to lose.
"""

import asyncio
from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime
from functools import lru_cache
from pathlib import Path
from typing import Literal

import yaml

from sarathi.domain.confirm import Decision, Lexicon, classify
from sarathi.domain.ledger import Entry
from sarathi.gateway.strings import text
from sarathi.store.errors import DraftIncomplete, DraftNotOpen, DraftVersionMismatch, NotFound
from sarathi.store.models import ConfirmUtterance, Draft, DraftStatus
from sarathi.store.service import Store

Reason = Literal[
    "ok",
    "rejected",  # the farmer said no or corrected the number
    "stale",  # the Draft was amended after the version being confirmed was shown
    "needs_farmer_yes",  # no usable "haan" yet: ask once, tap is on screen
    "readback_failed",  # the spoken read-back had a wrong number: tap only
    "not_open",
    "incomplete",
    "not_found",
]


@lru_cache
def lexicon(locale: str) -> Lexicon:
    path = Path(__file__).resolve().parent.parent / "i18n" / locale / "confirm.yaml"
    return Lexicon.model_validate(yaml.safe_load(path.read_text(encoding="utf-8")))


@dataclass(frozen=True)
class GateDecision:
    reason: Reason
    draft: Draft | None = None
    utterance: str | None = None

    @property
    def ok(self) -> bool:
        return self.reason == "ok"

    def speak(self, locale: str) -> str:
        """The Hindi sentence for a refusal, for the Tool's `for_model`."""
        key = {
            "not_open": "draft_not_open",
            "incomplete": "draft_incomplete",
            "stale": "needs_farmer_yes",
        }.get(self.reason, f"draft_{self.reason}" if self.reason == "not_found" else self.reason)
        return text(key, locale)


@dataclass(frozen=True)
class ConfirmResult:
    decision: GateDecision
    entry: Entry | None = None  # set when the Draft is (already) an Entry


class ConfirmGate:
    def __init__(
        self,
        store: Store,
        farmer_id: str,
        locale: str,
        now: Callable[[], datetime],
        *,
        wait_s: float = 1.5,  # HLD §9.2: transcription may lag the tool call
        settle_s: float = 0.2,  # after the first chunk, let the rest of the utterance land
    ):
        self._store = store
        self._farmer = farmer_id
        self._lex = lexicon(locale)
        self._now = now
        self._wait_s = wait_s
        self._settle_s = settle_s
        self._buf = ""
        self._buf_final = True
        self._chunk = asyncio.Event()
        self._lock = asyncio.Lock()
        self._shown: dict[str, int] = {}  # draft_id -> card_version this Session showed
        self._current: str | None = None  # the Draft the farmer is answering
        # Set when a new version is presented: farmer chunks still arriving belong to the turn
        # that asked for it, not to an answer. Cleared when the model starts speaking.
        self._stale_turn = False

    @property
    def current_draft_id(self) -> str | None:
        """The Draft whose Card this Session showed last (what an unnamed amend/cancel means)."""
        return self._current

    def focus(self, draft_id: str) -> None:
        """Make this Draft what an unnamed amend/cancel means, e.g. when its clarify Card went
        out. Grants no consent: `_shown` and the Draft's gate state are untouched."""
        self._current = draft_id

    # --- transcript of the current farmer turn ---

    def add_farmer_chunk(self, chunk: str, final: bool) -> None:
        if self._stale_turn:
            return
        sep = " " if self._buf and self._buf_final else ""
        self._buf += sep + chunk
        self._buf_final = final
        self._chunk.set()

    async def end_of_farmer_turn(self) -> None:
        """The model started answering: classify whatever the farmer said."""
        async with self._lock:
            self._stale_turn = False
            await self._settle()

    @property
    def awaiting_readback(self) -> bool:
        return self._stale_turn

    # --- Card presentation ---

    async def present(self, draft_id: str, *, resend: bool = False) -> None:
        """A Card went to the app: a new version resets consent, a re-send keeps it."""
        async with self._lock:
            draft = await self._store.get_draft(self._farmer, draft_id)
            if draft is None:
                return
            now = self._now()
            if resend:
                if draft.presented_at is None:
                    draft = await self._store.put_draft(
                        draft.model_copy(update={"presented_at": now}), now
                    )
            else:
                draft = await self._store.put_draft(
                    draft.model_copy(
                        update={
                            "presented_at": now,
                            "spoken_ok_at": None,
                            "confirm_utterance": None,
                        }
                    ),
                    now,
                )
                self._buf = ""  # older words belong to an older version
                self._stale_turn = True
            self._shown[draft_id] = draft.card_version
            self._current = draft_id

    async def mark_readback_failed(self, draft_id: str, version: int) -> None:
        async with self._lock:
            draft = await self._store.get_draft(self._farmer, draft_id)
            if draft is not None and draft.status == DraftStatus.OPEN:
                await self._store.put_draft(
                    draft.model_copy(update={"readback_failed_version": version}), self._now()
                )

    # --- the checks Hisaab calls ---

    async def verify_voice(self, draft_id: str) -> GateDecision:
        draft = await self._store.get_draft(self._farmer, draft_id)
        early = self._basic(draft)
        if early is not None:
            return early
        assert draft is not None
        shown = self._shown.get(draft_id)
        if shown != draft.card_version or self._current != draft_id:
            return GateDecision("needs_farmer_yes", draft)  # the farmer hasn't seen this version
        if draft.readback_failed_version == draft.card_version:
            return GateDecision("readback_failed", draft)
        async with self._lock:
            draft = await self._store.get_draft(self._farmer, draft_id) or draft
            if not self._has_yes(draft) and not self._buf:
                await self._wait_for_transcript()
            if self._buf:
                await self._settle()
            draft = await self._store.get_draft(self._farmer, draft_id) or draft
            if draft.card_version != shown:
                # amended while we waited: the yes was for the version the farmer saw
                return GateDecision("stale", draft)
        if draft.confirm_utterance and draft.confirm_utterance.decision == Decision.NEGATE:
            return GateDecision("rejected", draft)
        if self._has_yes(draft):
            return GateDecision(
                "ok", draft, draft.confirm_utterance.text if draft.confirm_utterance else None
            )
        return GateDecision("needs_farmer_yes", draft)

    async def verify_tap(self, draft_id: str, card_version: int) -> GateDecision:
        """A tap names the version the farmer saw; a later amend makes it stale."""
        draft = await self._store.get_draft(self._farmer, draft_id)
        early = self._basic(draft)
        if early is not None:
            return early
        assert draft is not None
        if draft.card_version != card_version:
            return GateDecision("rejected", draft)
        return GateDecision("ok", draft)

    async def commit(
        self, draft_id: str, *, via: Literal["voice", "tap"], card_version: int | None = None
    ) -> ConfirmResult:
        """Gate, then the transactional save. Idempotent: a second confirm returns the Entry."""
        if via == "voice":
            decision = await self.verify_voice(draft_id)
        else:
            assert card_version is not None
            decision = await self.verify_tap(draft_id, card_version)
        if decision.draft is not None and decision.draft.status == DraftStatus.CONFIRMED:
            entry = await self._store.confirm_draft(self._farmer, draft_id, self._now())
            return ConfirmResult(GateDecision("ok", decision.draft), entry)
        if not decision.ok:
            return ConfirmResult(decision)
        try:
            entry = await self._store.confirm_draft(
                self._farmer,
                draft_id,
                self._now(),
                source=via if via == "tap" else "voice",
                utterance_text=decision.utterance,
                expected_version=decision.draft.card_version if decision.draft else None,
            )
        except DraftVersionMismatch:
            return ConfirmResult(GateDecision("stale", decision.draft))
        except DraftNotOpen:
            return ConfirmResult(GateDecision("not_open", decision.draft))
        except DraftIncomplete:
            return ConfirmResult(GateDecision("incomplete", decision.draft))
        except NotFound:
            return ConfirmResult(GateDecision("not_found"))
        return ConfirmResult(decision, entry)

    # --- internals ---

    def _basic(self, draft: Draft | None) -> GateDecision | None:
        if draft is None:
            return GateDecision("not_found")
        if draft.status == DraftStatus.CONFIRMED:
            return None  # idempotent re-confirm; the store returns the same Entry
        if draft.status != DraftStatus.OPEN or (
            draft.expires_at is not None and draft.expires_at <= self._now()
        ):
            return GateDecision("not_open", draft)
        if draft.missing:
            return GateDecision("incomplete", draft)
        return None

    @staticmethod
    def _has_yes(draft: Draft) -> bool:
        return bool(
            draft.spoken_ok_at
            and draft.presented_at
            and draft.spoken_ok_at > draft.presented_at  # said after the Card was shown
        )

    async def _wait_for_transcript(self) -> None:
        self._chunk.clear()
        try:
            await asyncio.wait_for(self._chunk.wait(), self._wait_s)
        except TimeoutError:
            return
        await asyncio.sleep(self._settle_s)

    async def _settle(self) -> None:
        """Classify the buffered farmer turn against the Draft being answered (code, not model)."""
        text, self._buf = self._buf.strip(), ""
        if not text or self._current is None:
            return
        draft = await self._store.get_draft(self._farmer, self._current)
        if draft is None or draft.status != DraftStatus.OPEN:
            return
        if draft.card_version != self._shown.get(self._current):
            return  # words can only answer the version that was shown
        decision = classify(text, self._lex)
        if decision == Decision.UNCLEAR:
            return
        now = self._now()
        said = ConfirmUtterance(text=text, at=now, decision=decision.value)
        ok_at = now if decision == Decision.AFFIRM else None
        await self._store.put_draft(
            draft.model_copy(update={"spoken_ok_at": ok_at, "confirm_utterance": said}), now
        )
