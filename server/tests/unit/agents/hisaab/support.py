"""Seeded store and a ToolContext factory for Hisaab tests (Ramu: yearly ₹2,400, nothing paid)."""

import json
from datetime import date
from pathlib import Path

from jsonschema import Draft202012Validator

from sarathi.agents import hisaab
from sarathi.coordinator.gate import ConfirmGate
from sarathi.coordinator.registry import ToolContext, ToolRegistry
from sarathi.domain.ledger import Party, PartyKind
from sarathi.domain.workers import TermsKind, WorkerTerms
from sarathi.store.memory import memory_store
from sarathi.store.models import Crop, Farmer, MandiPriceToday, PricesToday
from tests.unit.coordinator.support import Clock

CARDS = json.loads((Path(__file__).resolve().parents[5] / "protocol/cards.schema.json").read_text())


def assert_valid_card(card) -> None:
    """Every Card we build matches protocol/cards.schema.json (invariant 8)."""
    if card is not None:
        schema = {"$ref": f"#/$defs/{card.card_type}", "$defs": CARDS["$defs"]}
        Draft202012Validator(schema).validate(card.payload)


FARMER = "demo_ramesh"
RAMU_TERMS = WorkerTerms(kind=TermsKind.YEARLY, amount_paise=240000, start_date=date(2026, 6, 1))


async def seeded_store(*, two_ramus: bool = False):
    store = memory_store()
    await store.put_farmer(
        Farmer(id=FARMER, name="रमेश", current_season_id="kharif-2026", mandi_ids=["indore"])
    )
    if two_ramus:
        await store.put_party(
            FARMER, Party(id="ramu_patel", name="रामू पटेल", kind=PartyKind.LABOURER)
        )
        await store.put_party(
            FARMER, Party(id="ramu_yadav", name="रामू यादव", kind=PartyKind.LABOURER)
        )
    else:
        await store.put_party(
            FARMER, Party(id="ramu", name="रामू", kind=PartyKind.LABOURER, terms=RAMU_TERMS)
        )
    await store.put_party(FARMER, Party(id="sharma", name="शर्मा खाद भंडार", kind=PartyKind.DEALER))
    await store.put_crop(
        Crop(id="soybean", names={"hi": "सोयाबीन", "en": "Soybean"}, agmarknet_commodity="Soyabean")
    )
    await store.put_prices_today(
        PricesToday(
            crop_id="soybean",
            as_of=date(2026, 11, 20),
            by_mandi={
                "indore": MandiPriceToday(
                    date=date(2026, 11, 20), min=470000, modal=480000, max=490000
                )
            },
        )
    )
    return store


class Env:
    def __init__(self, store, clock: Clock | None = None):
        self.store, self.clock = store, clock or Clock()
        self.registry = ToolRegistry([hisaab.AGENT])
        self.gate = ConfirmGate(self.store, FARMER, "hi", self.clock)  # one per Session

    def ctx(self) -> ToolContext:
        return ToolContext(FARMER, "s1", "hi", self.clock(), self.store, self.gate)

    async def call(self, name: str, args: dict):
        async def late(_):
            raise AssertionError("late delivery")

        result = await self.registry.call(self.ctx(), name, args, late)
        assert_valid_card(result.card)
        await self._present(result)
        return result

    async def tap(self, card_type: str, action: str, payload: dict, **msg):
        from types import SimpleNamespace

        result = await self.registry.tap(
            self.ctx(), card_type, action, payload, SimpleNamespace(**msg), lambda _: None
        )
        assert_valid_card(result.card)
        return result

    async def _present(self, result) -> None:
        # what the coordinator does when it sends a Card to the app
        if result.card is not None and result.card.card_type == "entry_confirm":
            await self.gate.present(result.card.payload["draft_id"])

    async def balance(self, party_id: str) -> int:
        bal = await self.store.get_balance(FARMER, party_id)
        return bal.balance_paise
