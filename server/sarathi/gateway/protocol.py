"""Pydantic mirror of protocol/ws_messages.schema.json and cards.schema.json (HLD §8).

The JSON Schemas are the source of truth; change them first. Money is integer paise,
dates are ISO strings in IST (kept as str so fixtures round-trip byte-for-byte).
"""

from typing import Annotated, Any, Literal

from pydantic import BaseModel, ConfigDict, Field, SerializeAsAny, TypeAdapter, model_validator

# Strict ints reject 400.0 and True. Dates stay str so fixtures round-trip byte for byte.
Paise = Annotated[int, Field(ge=0, strict=True)]
SignedPaise = Annotated[int, Field(strict=True)]  # balances, changes, profit
Date = Annotated[str, Field(pattern=r"^\d{4}-\d{2}-\d{2}$")]  # IST
DateTime = Annotated[
    str, Field(pattern=r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?\+05:30$")
]  # ISO 8601, IST only
EntryKind = Literal[
    "labour_payment", "labour_advance", "work_day", "piece_work", "input_purchase",
    "udhaar_repayment", "sale", "other_expense", "other_income", "worker_terms",
]  # fmt: skip


class _Model(BaseModel):
    model_config = ConfigDict(extra="forbid")


class LocalisedText(_Model):
    hi: str
    en: str


class Named(_Model):
    id: str
    names: LocalisedText


# ---- Card payloads (cards.schema.json) ----


class _Payload(_Model):
    speak: str
    as_of: DateTime
    source: str


class PriceRow(_Model):
    mandi: Named
    price_date: Date
    modal_paise: Paise
    min_paise: Paise
    max_paise: Paise
    prev_modal_paise: Paise | None = None
    change_paise: SignedPaise | None = None


class PriceToday(_Payload):
    crop: Named
    stale: bool
    rows: list[PriceRow]


class DatedPrice(_Model):
    paise: Paise
    date: Date


class TrendPoint(_Model):
    date: Date
    modal_paise: Paise


class PriceTrend(_Payload):
    crop: Named
    mandi: Named
    window_days: int
    direction: Literal["up", "down", "flat"]
    change_pct: float
    high: DatedPrice
    low: DatedPrice
    points: list[TrendPoint]


class CompareRow(_Model):
    mandi: Named
    modal_paise: Paise
    gap_paise: Paise
    best: bool


class MandiCompare(_Payload):
    crop: Named
    rows: list[CompareRow]


class DraftLine(_Model):
    amount_paise: Paise
    party_name: str | None = None
    category: str | None = None
    qty: float | None = None
    unit: str | None = None
    rate_paise: Paise | None = None
    crop: str | None = None
    attendance: Literal["present", "half", "leave"] | None = None
    note: str | None = None


class EntryConfirm(_Payload):
    draft_id: str
    card_version: int = Field(strict=True)
    kind: EntryKind
    date: Date
    total_paise: Paise
    missing: list[str]
    lines: list[DraftLine]


class EntrySaved(_Payload):
    entry_id: str
    kind: EntryKind
    amount_paise: Paise
    date: Date
    undo_until: DateTime
    party_name: str | None = None
    balance_paise: SignedPaise | None = None
    vs_modal_paise: SignedPaise | None = None


class EntryCancelled(_Payload):
    draft_id: str


class EntryVoided(_Payload):
    entry_id: str
    kind: EntryKind
    amount_paise: Paise
    party_name: str | None = None


class Balance(_Payload):
    party_id: str
    party_name: str
    terms_kind: Literal["yearly", "daily", "per_unit", "udhaar"]
    earned_paise: Paise
    paid_paise: Paise
    balance_paise: SignedPaise
    agreed_paise: Paise | None = None


class SeasonSummary(_Payload):
    season_id: str
    sales_paise: Paise
    costs_paise: Paise
    profit_paise: SignedPaise
    costs_by_category: dict[str, Paise]
    dues_to_pay_paise: Paise
    dues_to_receive_paise: Paise


class MonthTotals(_Payload):
    month: str  # YYYY-MM
    sales_paise: Paise
    costs_paise: Paise
    costs_by_category: dict[str, Paise]


class ListedEntry(_Model):
    entry_id: str
    kind: EntryKind
    amount_paise: Paise
    date: Date
    status: Literal["active", "voided"]
    party_name: str | None = None


class EntryList(_Payload):
    entries: list[ListedEntry]


class ClarifyOption(_Model):
    value: str
    label: str | None = None
    names: LocalisedText | None = None


class Clarify(_Payload):
    field: str
    options: list[ClarifyOption]


class Candidate(_Model):
    problem_id: str
    names: LocalisedText
    confidence: Literal["high", "medium", "low"]
    matched: list[str]


class Diagnosis(_Payload):
    diagnosis_id: str
    crop: Named
    escalate: bool
    candidates: list[Candidate]


class Remedy(_Payload):
    diagnosis_id: str
    problem_id: str
    names: LocalisedText
    actions: list[LocalisedText]
    ppe: list[LocalisedText]
    organic: list[LocalisedText]
    watch_for: list[LocalisedText]
    dose: LocalisedText | None = None
    phi_days: int | None = Field(default=None, ge=0, strict=True)


class Helpline(_Model):
    names: LocalisedText
    phone: str


class Escalate(_Payload):
    reason: str
    helpline: Helpline


class PriceFact(_Model):
    crop: Named
    best_mandi: Named
    modal_paise: Paise
    change_paise: SignedPaise | None = None  # absent when there is no earlier report


class DueFact(_Model):
    party_name: str
    balance_paise: SignedPaise


class Todo(_Model):
    code: str
    params: dict[str, Any] | None = None


class Roundup(_Payload):
    dues: list[DueFact]
    todos: list[Todo]
    price: PriceFact | None = None


class Briefing(Roundup):
    briefing_id: str
    date: Date


class ProfileCrop(_Model):
    crop: Named
    area_acres: float


class Profile(_Payload):
    workers: list[str]
    crops: list[ProfileCrop]
    mandis: list[Named]
    name: str | None = None
    village: str | None = None
    district: str | None = None


class Notice(_Payload):
    notice_kind: Literal["disclaimer", "consent", "error", "info"]
    code: str
    params: dict[str, Any] | None = None


CARD_PAYLOADS: dict[str, type[_Payload]] = {
    "price_today": PriceToday,
    "price_trend": PriceTrend,
    "mandi_compare": MandiCompare,
    "entry_confirm": EntryConfirm,
    "entry_saved": EntrySaved,
    "entry_cancelled": EntryCancelled,
    "entry_voided": EntryVoided,
    "balance": Balance,
    "season_summary": SeasonSummary,
    "month_totals": MonthTotals,
    "entry_list": EntryList,
    "clarify": Clarify,
    "diagnosis": Diagnosis,
    "remedy": Remedy,
    "escalate": Escalate,
    "roundup": Roundup,
    "briefing": Briefing,
    "profile": Profile,
    "notice": Notice,
}

# ---- WebSocket messages (ws_messages.schema.json) ----


class _Envelope(_Model):
    id: str
    ts: DateTime


class SessionStart(_Envelope):
    type: Literal["session.start"] = "session.start"
    mode: Literal["talk", "onboarding"]
    client_version: str
    screen: str
    locale: Literal["hi", "en"]


class SessionEnd(_Envelope):
    type: Literal["session.end"] = "session.end"


class ActivityStart(_Envelope):
    type: Literal["activity.start"] = "activity.start"


class ActivityEnd(_Envelope):
    type: Literal["activity.end"] = "activity.end"


class UiAction(_Envelope):
    type: Literal["ui.action"] = "ui.action"
    card_id: str
    action: Literal["confirm", "cancel", "undo", "choose"]
    value: str | None = None
    card_version: int | None = Field(default=None, ge=1, strict=True)

    @model_validator(mode="after")
    def _confirm_names_version(self) -> "UiAction":
        # HLD 9.2: a tap confirms the card_version the farmer saw, never a later amend.
        if self.action == "confirm" and self.card_version is None:
            raise ValueError("card_version is required for confirm")
        return self


class UiSpeak(_Envelope):
    type: Literal["ui.speak"] = "ui.speak"
    card_id: str


class ImageAttached(_Envelope):
    type: Literal["image.attached"] = "image.attached"
    photo_id: str
    storage_path: str
    crop_hint: str | None = None


class Ping(_Envelope):
    type: Literal["ping"] = "ping"


class SessionReady(_Envelope):
    type: Literal["session.ready"] = "session.ready"
    session_id: str


class Caption(_Envelope):
    type: Literal["caption"] = "caption"
    role: Literal["farmer", "sarathi"]
    text: str
    final: bool


class Interrupted(_Envelope):
    type: Literal["interrupted"] = "interrupted"


class TurnComplete(_Envelope):
    type: Literal["turn.complete"] = "turn.complete"


class AgentStatus(_Envelope):
    type: Literal["agent.status"] = "agent.status"
    agent: Literal["mandi", "hisaab", "crop", "sarathi"]
    state: Literal["working", "done"]


class CardMessage(_Envelope):
    type: Literal["card"] = "card"
    card_id: str
    card_type: str
    payload: SerializeAsAny[_Payload]
    replaces: str | None = None

    @model_validator(mode="before")
    @classmethod
    def _typed_payload(cls, data: Any) -> Any:
        # The payload model is chosen by card_type (HLD §8.3).
        if isinstance(data, dict) and isinstance(data.get("payload"), dict):
            model = CARD_PAYLOADS[data["card_type"]]
            return {**data, "payload": model.model_validate(data["payload"])}
        return data


class Navigate(_Envelope):
    type: Literal["navigate"] = "navigate"
    screen: str
    params: dict[str, Any]


class Error(_Envelope):
    type: Literal["error"] = "error"
    code: str
    message: str
    recoverable: bool


class SessionClosed(_Envelope):
    type: Literal["session.closed"] = "session.closed"
    reason: str


_client = Annotated[
    SessionStart | SessionEnd | ActivityStart | ActivityEnd | UiAction | UiSpeak | ImageAttached
    | Ping,
    Field(discriminator="type"),
]  # fmt: skip
_server = Annotated[
    SessionReady | Caption | Interrupted | TurnComplete | AgentStatus | CardMessage | Navigate
    | Error | SessionClosed,
    Field(discriminator="type"),
]  # fmt: skip
_CLIENT = TypeAdapter(_client)
_SERVER = TypeAdapter(_server)


def parse_client_message(data: dict[str, Any]):
    return _CLIENT.validate_python(data)


def parse_server_message(data: dict[str, Any]):
    return _SERVER.validate_python(data)
