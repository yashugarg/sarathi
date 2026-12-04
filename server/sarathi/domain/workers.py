"""Worker Terms and earnings from Work days and Piece work (PRD H-19, H-20; HLD §9.3)."""

from datetime import date
from decimal import ROUND_HALF_UP, Decimal
from enum import StrEnum

from pydantic import BaseModel, ConfigDict

from sarathi.domain.money import Paise


class TermsKind(StrEnum):
    YEARLY = "yearly"
    DAILY = "daily"
    PER_UNIT = "per_unit"


class Attendance(StrEnum):
    PRESENT = "present"
    HALF = "half"
    LEAVE = "leave"


class WorkerTerms(BaseModel):
    model_config = ConfigDict(frozen=True)

    kind: TermsKind
    amount_paise: Paise | None = None  # yearly: agreed amount for the term
    rate_paise: Paise | None = None  # daily: per day; per_unit: per unit
    unit: str | None = None
    start_date: date
    end_date: date | None = None


# Half-days are counted in half-units so the wage stays integer paise.
_HALVES = {Attendance.PRESENT: 2, Attendance.HALF: 1, Attendance.LEAVE: 0}


def daily_earned(rate_paise: Paise, attendance: list[Attendance]) -> Paise:
    halves = sum(_HALVES[a] for a in attendance)
    return (rate_paise * halves + 1) // 2  # round half-paise up


def piece_earned(rate_paise: Paise, qty: Decimal) -> Paise:
    return int((qty * rate_paise).quantize(Decimal(1), rounding=ROUND_HALF_UP))


def yearly_earned(terms: WorkerTerms) -> Paise:
    # D-6: Leave is recorded, not deducted, so a Yearly worker always earns the agreed amount.
    return terms.amount_paise or 0
