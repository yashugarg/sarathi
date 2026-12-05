"""Tool result types shared by Agents and the gateway (no voice-model imports: agents use this)."""

from dataclasses import dataclass
from datetime import timedelta, timezone
from typing import Any, Literal

IST = timezone(timedelta(hours=5, minutes=30))
AgentName = Literal["mandi", "hisaab", "crop", "sarathi"]


@dataclass(frozen=True)
class Card:
    """A protocol `card` message body; `payload` must match cards.schema.json for `card_type`."""

    card_type: str
    payload: dict[str, Any]
    card_id: str | None = None  # generated when omitted
    replaces: str | None = None


@dataclass(frozen=True)
class ToolResult:
    for_model: dict[str, Any]  # always carries `speak`; `numbers` lists paise amounts it states
    card: Card | None = None
    navigate: tuple[str, dict[str, Any]] | None = None  # (screen, params) -> `navigate` event
    context_update: str | None = None  # sent to the model as a "[context update]" turn
    extra_cards: tuple[Card, ...] = ()  # sent after `card`, in order (crop doctor: remedy, notice)
