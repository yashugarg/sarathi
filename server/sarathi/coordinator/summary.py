"""What each Agent contributes to the Roundup and the Briefing (`Agent.summary_today`).

Facts only, already computed in domain/: the Roundup picks the words (domain.briefing) and the
Card shape. Tickets 12 (Mandi), 14 (Hisaab) and 15 (Crop) each return one `AgentSummary` field:

    mandi  -> price      hisaab -> dues      crop -> follow_ups

and register it with one line: `Agent(..., summary_today=summary_today)`.
"""

from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field

from sarathi.domain.briefing import Due, FollowUp
from sarathi.domain.prices import InsightFacts, RankedMandi
from sarathi.store.models import Farmer
from sarathi.store.service import Store


class Named(BaseModel):
    """A crop or mandi as the Card carries it: id plus `names{hi,en}`."""

    model_config = ConfigDict(frozen=True)

    id: str
    names: dict[str, str]

    def in_(self, locale: str) -> str:
        return self.names.get(locale) or self.names["hi"]


class PriceSummary(BaseModel):
    """Mandi's part: the farmer's main crop across their mandis."""

    model_config = ConfigDict(frozen=True)

    crop: Named
    mandis: list[Named]  # every mandi named in `ranking` / `insight`
    ranking: list[RankedMandi]  # domain.prices.rank_mandis: best first; empty if no price at all
    insight: InsightFacts | None = None


class AgentSummary(BaseModel):
    """Every field is optional: an Agent fills only its own."""

    model_config = ConfigDict(frozen=True)

    price: PriceSummary | None = None
    dues: list[Due] = Field(default_factory=list)  # Hisaab: largest first
    follow_ups: list[FollowUp] = Field(default_factory=list)  # Crop


@dataclass(frozen=True)
class SummaryContext:
    """No live session is needed: the Briefing job calls providers with no farmer connected."""

    farmer: Farmer
    store: Store
    now: datetime  # IST

    @property
    def today(self) -> date:
        return self.now.date()


SummaryProvider = Callable[[SummaryContext], Awaitable[AgentSummary]]
