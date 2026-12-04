"""The Roundup: every Agent's `summary_today()` merged (V-6, HLD §13).

Powers the `get_daily_roundup` Tool ("आज का हाल बताओ") and the morning Briefing job. Numbers come
from the Agents' computed facts; the wording comes from domain.briefing templates (no model).
"""

import asyncio
import logging
from collections.abc import Callable
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Any

from pydantic import BaseModel

from sarathi.coordinator.registry import Agent, ToolContext, ToolDef
from sarathi.coordinator.summary import AgentSummary, Named, SummaryContext
from sarathi.domain.briefing import BriefingFacts, render_briefing
from sarathi.gateway.results import AgentName, Card, ToolResult
from sarathi.gateway.strings import text
from sarathi.i18n import load_templates
from sarathi.store.models import Farmer
from sarathi.store.service import Store

log = logging.getLogger(__name__)

PROVIDER_TIMEOUT_S = 2.0  # inside the 3 s read deadline (HLD §7.4)
SOURCE = "ledger"
TODO_SEND_PLOT_PHOTO = "send_plot_photo"


@dataclass
class Roundup:
    facts: BriefingFacts
    price: dict[str, Any] | None  # Card `price` object
    dues: list[dict[str, Any]]  # Card `dues`; balance_paise > 0 means the farmer owes (ledger)
    todos: list[dict[str, Any]]
    numbers: list[int]  # paise amounts the speech states
    failed: list[AgentName] = field(default_factory=list)
    locale: str = "hi"

    def speak(self, *, greeting: bool) -> str:
        t = load_templates(self.locale)
        parts = [render_briefing(self.facts, t, greeting=greeting)]
        parts += [
            text("roundup_unavailable", self.locale, agent=text(f"agent_{a}", self.locale))
            for a in self.failed
        ]
        return " ".join(parts)

    def share(self) -> dict[str, Any]:
        """The facts a `roundup` and a `briefing` Card share."""
        share: dict[str, Any] = {"dues": self.dues, "todos": self.todos}
        if self.price is not None:
            share["price"] = self.price
        return share


async def _run(agent: Agent, ctx: SummaryContext) -> AgentSummary | None:
    assert agent.summary_today is not None
    try:
        return await asyncio.wait_for(agent.summary_today(ctx), PROVIDER_TIMEOUT_S)
    except Exception:  # one Agent failing must not sink the others (NF-8)
        log.exception("summary_today failed", extra={"agent": agent.name})
        return None


async def build_roundup(
    store: Store, farmer: Farmer, now: datetime, agents: list[Agent], locale: str
) -> Roundup:
    providers = [a for a in agents if a.summary_today is not None]
    ctx = SummaryContext(farmer, store, now)
    results = await asyncio.gather(*(_run(a, ctx) for a in providers))
    summaries = [r for r in results if r is not None]
    failed = [a.name for a, r in zip(providers, results, strict=True) if r is None]

    price = next((s.price for s in summaries if s.price is not None), None)
    dues = [d for s in summaries for d in s.dues]
    follow_ups = [f for s in summaries for f in s.follow_ups]

    if price is not None:
        crop_name = price.crop.in_(locale)
        mandi_names = {m.id: m.in_(locale) for m in price.mandis}
    else:  # Mandi is missing or failed: the price sentence says "not found", with the crop's name
        crop = await store.get_crop(farmer.main_crop) if farmer.main_crop else None
        crop_name = crop.names.get(locale, crop.names["hi"]) if crop else (farmer.main_crop or "")
        mandi_names = {}

    facts = BriefingFacts(
        today=now.date(),
        farmer_name=farmer.name,
        crop_name=crop_name,
        mandi_names=mandi_names,
        ranking=price.ranking if price else [],
        insight=price.insight if price else None,
        dues=dues,
        follow_ups=follow_ups,
    )

    card_price = None
    numbers: list[int] = []
    if price is not None and price.ranking:
        best = price.ranking[0]
        best_mandi = next(m for m in price.mandis if m.id == best.mandi_id)
        card_price = {
            "crop": price.crop.model_dump(),
            "best_mandi": best_mandi.model_dump(),
            "modal_paise": best.price.modal_paise,
        }
        if best.price.change_paise is not None:  # never a made-up 0 (invariant 1)
            card_price["change_paise"] = best.price.change_paise
        numbers.append(best.price.modal_paise)
        if price.insight is not None and price.insight.gap_paise:
            numbers.append(price.insight.gap_paise)
    numbers += [d.amount_paise for d in dues]

    return Roundup(
        facts=facts,
        price=card_price,
        dues=[
            {
                "party_name": d.party_name,
                "balance_paise": d.amount_paise
                if d.direction == "farmer_owes"
                else -d.amount_paise,
            }
            for d in dues
        ],
        todos=[{"code": TODO_SEND_PLOT_PHOTO, "params": {"plot": f.plot_name}} for f in follow_ups],
        numbers=numbers,
        failed=failed,
        locale=locale,
    )


class NoArgs(BaseModel):
    pass


def agent(agents: Callable[[], list[Agent]]) -> Agent:
    """The Roundup Tool. `agents` is read per call so later registrations count."""

    async def get_daily_roundup(ctx: ToolContext, args: NoArgs) -> ToolResult:
        farmer = await ctx.store.get_farmer(ctx.farmer_id)
        if farmer is None:
            raise LookupError(f"farmer {ctx.farmer_id} not found")
        roundup = await build_roundup(ctx.store, farmer, ctx.now, agents(), ctx.locale)
        speak = roundup.speak(greeting=False)
        card = Card(
            "roundup",
            {
                "speak": speak,
                "as_of": ctx.now.isoformat(timespec="seconds"),
                "source": SOURCE,
                **roundup.share(),
            },
        )
        return ToolResult({"speak": speak, "numbers": roundup.numbers}, card=card)

    return Agent(
        name="sarathi",
        package=Path(__file__).parent,
        tools=(
            ToolDef(
                "get_daily_roundup",
                "Today's roundup: price, dues and to-dos in one go (V-6).",
                NoArgs,
                get_daily_roundup,
            ),
        ),
    )


__all__ = ["Named", "Roundup", "agent", "build_roundup"]
