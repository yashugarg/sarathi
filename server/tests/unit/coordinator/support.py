"""Test doubles for the coordinator: a Hisaab-like Agent built on the real confirm gate.

It is what ticket 13 will do for real: draft/amend create Cards, confirm calls `gate.commit`.
"""

import asyncio
from datetime import datetime, timedelta
from pathlib import Path

from pydantic import BaseModel

from sarathi.coordinator.coordinator import Coordinator, Timing
from sarathi.coordinator.registry import ActionDef, Agent, Deadlines, ToolContext, ToolDef
from sarathi.domain.ledger import EntryKind, Party, PartyKind
from sarathi.gateway.auth import AuthError
from sarathi.gateway.live import LiveDeps
from sarathi.gateway.results import IST, Card, ToolResult
from sarathi.gateway.strings import text
from sarathi.main import create_app
from sarathi.store.memory import memory_store
from sarathi.store.models import Draft, Farmer


class FakeVerifier:
    async def verify(self, token: str) -> str:
        if token != "good":
            raise AuthError("bad token")
        return "demo_ramesh"


class Clock:
    """Strictly increasing: every read is one second later, so 'after' is always provable."""

    def __init__(self) -> None:
        self.t = datetime(2026, 11, 20, 6, 30, tzinfo=IST)

    def __call__(self) -> datetime:
        self.t += timedelta(seconds=1)
        return self.t


class DraftArgs(BaseModel):
    draft_id: str = "d1"
    rupees: int


class AmendArgs(BaseModel):
    draft_id: str
    rupees: int


class ConfirmArgs(BaseModel):
    draft_id: str


class SlowArgs(BaseModel):
    seconds: float


def confirm_card(ctx: ToolContext, d: Draft, replaces: str | None = None) -> Card:
    amount = d.fields["amount_paise"]
    return Card(
        "entry_confirm",
        {
            "speak": "रामू को पेशगी",
            "as_of": ctx.now.isoformat(timespec="seconds"),
            "source": "ledger",
            "draft_id": d.id,
            "card_version": d.card_version,
            "kind": "labour_advance",
            "date": "2026-11-20",
            "total_paise": amount,
            "missing": [],
            "lines": [{"amount_paise": amount, "party_name": "रामू"}],
        },
        card_id=f"card-{d.id}",
        replaces=replaces,
    )


async def draft(ctx: ToolContext, a: DraftArgs) -> ToolResult:
    d = Draft(
        id=a.draft_id,
        farmer_id=ctx.farmer_id,
        kind=EntryKind.LABOUR_ADVANCE,
        fields={"party_id": "ramu", "amount_paise": a.rupees * 100, "date": "2026-11-20"},
    )
    d = await ctx.store.put_draft(d, ctx.now)
    return ToolResult({"draft_id": d.id, "speak": "पूछिए"}, confirm_card(ctx, d))


async def amend(ctx: ToolContext, a: AmendArgs) -> ToolResult:
    d = await ctx.store.get_draft(ctx.farmer_id, a.draft_id)
    assert d is not None
    d = d.model_copy(
        update={
            "fields": {**d.fields, "amount_paise": a.rupees * 100},
            "card_version": d.card_version + 1,
            "spoken_ok_at": None,
        }
    )
    d = await ctx.store.put_draft(d, ctx.now)
    return ToolResult({"draft_id": d.id, "speak": "बदल दिया"}, confirm_card(ctx, d, "card-" + d.id))


def saved(ctx: ToolContext, entry) -> ToolResult:
    return ToolResult(
        {"speak": "लिख दिया", "entry_id": entry.id},
        Card(
            "entry_saved",
            {
                "speak": "लिख दिया",
                "as_of": ctx.now.isoformat(timespec="seconds"),
                "source": "ledger",
                "entry_id": entry.id,
                "kind": "labour_advance",
                "amount_paise": entry.amount_paise,
                "date": "2026-11-20",
                "undo_until": (ctx.now + timedelta(seconds=10)).isoformat(timespec="seconds"),
            },
        ),
    )


async def confirm(ctx: ToolContext, a: ConfirmArgs) -> ToolResult:
    result = await ctx.gate.commit(a.draft_id, via="voice")
    if result.entry is None:
        return ToolResult(
            {"status": result.decision.reason, "speak": result.decision.speak(ctx.locale)}
        )
    return saved(ctx, result.entry)


async def tap_confirm(ctx: ToolContext, payload: dict, msg) -> ToolResult:
    result = await ctx.gate.commit(payload["draft_id"], via="tap", card_version=msg.card_version)
    if result.entry is None:
        return ToolResult(
            {"status": result.decision.reason, "speak": result.decision.speak(ctx.locale)}
        )
    return saved(ctx, result.entry)


async def add_worker(ctx: ToolContext, a: ConfirmArgs) -> ToolResult:
    return ToolResult({"speak": "जोड़ दिया"}, context_update="new worker: Gopal")


class Hooks:
    """Lets a test slow the tools down."""

    read_delay = 0.0
    write_delay = 0.0


async def slow_read(ctx: ToolContext, a: SlowArgs) -> ToolResult:
    await asyncio.sleep(a.seconds)
    return ToolResult({"speak": "देर हुई"})


async def slow_write(ctx: ToolContext, a: ConfirmArgs) -> ToolResult:
    await asyncio.sleep(Hooks.write_delay)
    return await confirm(ctx, a)


async def boom(ctx: ToolContext, a: ConfirmArgs) -> ToolResult:
    raise RuntimeError("db down")


def draft_card(ctx: ToolContext, d: Draft) -> Card:
    return confirm_card(ctx, d)


HISAAB = Agent(
    name="hisaab",
    package=Path(__file__).parent,
    tools=(
        ToolDef("hisaab_draft", "Draft", DraftArgs, draft, "write"),
        ToolDef("hisaab_amend", "Amend", AmendArgs, amend, "write"),
        ToolDef("hisaab_confirm", "Confirm", ConfirmArgs, confirm, "write"),
        ToolDef("slow_read", "slow", SlowArgs, slow_read, "read"),
        ToolDef("slow_confirm", "slow write", ConfirmArgs, slow_write, "write"),
        ToolDef("add_worker", "worker", ConfirmArgs, add_worker, "write"),
        ToolDef("boom", "boom", ConfirmArgs, boom, "read"),
    ),
    actions=(ActionDef("entry_confirm", "confirm", tap_confirm),),
    draft_card=draft_card,
)


async def seeded_store():
    store = memory_store()
    await store.put_farmer(Farmer(id="demo_ramesh", name="रमेश", current_season_id="kharif-2026"))
    await store.put_party("demo_ramesh", Party(id="ramu", name="रामू", kind=PartyKind.LABOURER))
    return store


def coordinator(store, clock: Clock, **timing) -> Coordinator:
    deadlines = timing.pop("deadlines", Deadlines())
    return Coordinator(store, [HISAAB], now=clock, timing=Timing(deadlines=deadlines, **timing))


def app_for(provider, coord: Coordinator, clock: Clock):
    return create_app(LiveDeps(verifier=FakeVerifier(), provider=provider, tools=coord, now=clock))


__all__ = ["text"]
