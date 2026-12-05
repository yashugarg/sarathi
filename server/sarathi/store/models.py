"""Stored documents that have no domain model: Farmer, Plot, Draft, Feed and friends (HLD §9.1)."""

from datetime import date, datetime, timedelta
from enum import StrEnum
from typing import Any, Literal

from pydantic import BaseModel, Field

from sarathi.domain.ledger import EntryKind
from sarathi.domain.money import Paise

DRAFT_TTL = timedelta(minutes=15)  # HLD §7.2: counted from the Draft's last change


class Consent(BaseModel):
    version: str
    at: datetime


class Farmer(BaseModel):
    id: str
    name: str
    honorific: str | None = None
    village: str | None = None
    district: str | None = None
    state: str | None = None
    locale: str = "hi"
    bigha_acres_factor: float | None = None
    main_crop: str | None = None
    mandi_ids: list[str] = Field(default_factory=list)
    briefing_time: str = "06:00"
    current_season_id: str | None = None
    consent: Consent | None = None  # O-4 basic
    onboarding_done: list[str] = Field(default_factory=list)  # steps answered or skipped (O-2)


class Plot(BaseModel):
    id: str
    name: str
    area_acres: float
    tenure: str = "owned"  # owned | leased | batai
    crop_by_season: dict[str, str] = Field(default_factory=dict)


class DraftStatus(StrEnum):
    OPEN = "open"
    CONFIRMED = "confirmed"
    CANCELLED = "cancelled"
    EXPIRED = "expired"


class ConfirmUtterance(BaseModel):
    text: str
    at: datetime
    decision: str


class Draft(BaseModel):
    """Belongs to the farmer, not to a connection. `fields` holds JSON-form values (ISO dates)."""

    id: str
    farmer_id: str
    kind: EntryKind
    fields: dict[str, Any] = Field(default_factory=dict)
    missing: list[str] = Field(default_factory=list)
    presented_at: datetime | None = None
    card_version: int = 1
    status: DraftStatus = DraftStatus.OPEN
    created_at: datetime | None = None
    updated_at: datetime | None = None
    expires_at: datetime | None = None
    spoken_ok_at: datetime | None = None
    confirm_utterance: ConfirmUtterance | None = None
    readback_failed_version: int | None = None  # HLD §9.4: voice-confirm blocked for that version


class FeedItem(BaseModel):
    """Structured only: the app renders the title from ARB (HLD §6.5)."""

    id: str
    agent: str
    kind: str
    params: dict[str, Any] = Field(default_factory=dict)
    card_type: str | None = None
    ts: datetime


class FollowUp(BaseModel):
    """A check-back on a plot (PRD C-7, P-4); the Briefing asks for it once `due` has come."""

    status: Literal["open", "done"] = "open"
    due: date
    ask: str = "plot_photo"


class Diagnosis(BaseModel):
    id: str
    photo_path: str | None = None
    crop: str
    plot_id: str | None = None
    answers: dict[str, Any] = Field(default_factory=dict)
    candidates: list[dict[str, Any]] = Field(default_factory=list)
    remedy: dict[str, Any] | None = None
    sources: list[str] = Field(default_factory=list)
    escalate: bool = False
    follow_up: FollowUp | None = None
    model: str | None = None
    created_at: datetime


class Briefing(BaseModel):
    date: date
    facts: dict[str, Any] = Field(default_factory=dict)
    locale: str = "hi"
    text: str = ""
    audio_path: str | None = None
    generated_at: datetime
    played_at: datetime | None = None


class Mandi(BaseModel):
    id: str
    names: dict[str, str]
    district: str
    state: str
    agmarknet_market: str
    lat: float | None = None
    lng: float | None = None


class Crop(BaseModel):
    id: str
    names: dict[str, str]
    agmarknet_commodity: str
    msp_paise_per_qtl: Paise | None = None


class PricePoint(BaseModel):
    date: date
    min: Paise
    modal: Paise
    max: Paise
    variety: str | None = None
    arrivals_t: float | None = None


class PriceSeries(BaseModel):
    crop_id: str
    mandi_id: str
    variety: str | None = None
    points: list[PricePoint] = Field(default_factory=list)  # last 120 days, sorted
    last_date: date | None = None
    source: str = "agmarknet"
    fetched_at: datetime | None = None


class MandiPriceToday(BaseModel):
    date: date
    min: Paise
    modal: Paise
    max: Paise
    prev_modal: Paise | None = None


class PricesToday(BaseModel):
    crop_id: str
    by_mandi: dict[str, MandiPriceToday] = Field(default_factory=dict)
    as_of: date
