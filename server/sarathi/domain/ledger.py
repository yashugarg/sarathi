"""Ledger core: Draft validation, Balances, Season summary (PRD H-6..H-8, H-18..H-22; HLD §9)."""

from collections import defaultdict
from datetime import date, timedelta
from decimal import Decimal
from enum import StrEnum

from pydantic import BaseModel, ConfigDict, Field

from sarathi.domain.money import Paise
from sarathi.domain.workers import (
    Attendance,
    TermsKind,
    WorkerTerms,
    daily_earned,
    piece_earned,
    yearly_earned,
)

MAX_AMOUNT_PAISE = 10_00_000_00  # ₹10,00,000: above this, a voice-captured amount is a slip
DATE_WINDOW_DAYS = 366
LABOUR = "labour"


class EntryKind(StrEnum):
    LABOUR_PAYMENT = "labour_payment"
    LABOUR_ADVANCE = "labour_advance"
    WORK_DAY = "work_day"
    PIECE_WORK = "piece_work"
    INPUT_PURCHASE = "input_purchase"
    UDHAAR_REPAYMENT = "udhaar_repayment"
    SALE = "sale"
    OTHER_EXPENSE = "other_expense"
    OTHER_INCOME = "other_income"
    WORKER_TERMS = "worker_terms"


class PartyKind(StrEnum):
    LABOURER = "labourer"
    DEALER = "dealer"
    TRADER = "trader"
    LANDOWNER = "landowner"
    OTHER = "other"


class EntryStatus(StrEnum):
    ACTIVE = "active"
    VOIDED = "voided"


class Entry(BaseModel):
    model_config = ConfigDict(frozen=True)

    id: str
    kind: EntryKind
    date: date
    party_id: str | None = None
    category: str | None = None
    amount_paise: Paise = 0
    qty: Decimal | None = None
    rate_paise: Paise | None = None
    credit: bool = False  # udhaar
    crop: str | None = None
    unit: str | None = None
    plot_id: str | None = None
    mandi_id: str | None = None
    season_id: str | None = None
    attendance: Attendance | None = None
    vs_modal_paise: int | None = None  # H-21: rate minus that day's Modal price
    status: EntryStatus = EntryStatus.ACTIVE


class Party(BaseModel):
    model_config = ConfigDict(frozen=True)

    id: str
    name: str
    kind: PartyKind
    terms: WorkerTerms | None = None
    aliases: list[str] = Field(default_factory=list)  # H-5: nicknames the farmer uses


class PartyBalance(BaseModel):
    earned_paise: Paise = 0
    paid_paise: Paise = 0
    balance_paise: Paise = 0  # +ve = farmer owes


class MonthTotals(BaseModel):
    sales_paise: Paise = 0
    costs_paise: Paise = 0
    costs_by_category: dict[str, Paise] = Field(default_factory=dict)


class SeasonSummary(BaseModel):
    sales_paise: Paise = 0
    costs_paise: Paise = 0
    profit_paise: Paise = 0
    costs_by_category: dict[str, Paise] = Field(default_factory=dict)
    by_month: dict[str, MonthTotals] = Field(default_factory=dict)
    dues_to_pay_paise: Paise = 0
    dues_to_receive_paise: Paise = 0


class Projections(BaseModel):
    parties: dict[str, PartyBalance]
    summary: SeasonSummary


def _active(entries: list[Entry]) -> list[Entry]:
    return [e for e in entries if e.status == EntryStatus.ACTIVE]


def _month(d: date) -> str:
    return d.strftime("%Y-%m")


def _piece_amount(e: Entry, terms: WorkerTerms) -> Paise:
    return piece_earned(e.rate_paise or terms.rate_paise or 0, e.qty or Decimal(0))


def _earned(terms: WorkerTerms | None, mine: list[Entry]) -> Paise:
    if terms is None:
        return 0
    if terms.kind == TermsKind.YEARLY:
        return yearly_earned(terms)
    if terms.kind == TermsKind.DAILY:
        days = [e.attendance for e in mine if e.kind == EntryKind.WORK_DAY and e.attendance]
        return daily_earned(terms.rate_paise or 0, days)
    return sum(_piece_amount(e, terms) for e in mine if e.kind == EntryKind.PIECE_WORK)


def _party_balance(party: Party, live: list[Entry]) -> PartyBalance:
    mine = [e for e in live if e.party_id == party.id]
    if party.kind == PartyKind.DEALER:
        earned = sum(
            e.amount_paise for e in mine if e.kind == EntryKind.INPUT_PURCHASE and e.credit
        )
        paid_kinds = {EntryKind.UDHAAR_REPAYMENT}
    else:
        earned = _earned(party.terms, mine)
        paid_kinds = {EntryKind.LABOUR_PAYMENT, EntryKind.LABOUR_ADVANCE}
    paid = sum(e.amount_paise for e in mine if e.kind in paid_kinds)
    return PartyBalance(earned_paise=earned, paid_paise=paid, balance_paise=earned - paid)


def _labour_accruals(live: list[Entry], parties: list[Party]) -> list[tuple[str, Paise]]:
    """(month, earned paise) pieces of labour cost; labour counts when earned, not when paid."""
    out: list[tuple[str, Paise]] = []
    for party in parties:
        terms = party.terms
        if terms is None:
            continue
        if terms.kind == TermsKind.YEARLY:
            out.append((_month(terms.start_date), yearly_earned(terms)))
            continue
        for e in live:
            if e.party_id != party.id:
                continue
            if terms.kind == TermsKind.DAILY and e.kind == EntryKind.WORK_DAY and e.attendance:
                out.append((_month(e.date), daily_earned(terms.rate_paise or 0, [e.attendance])))
            elif terms.kind == TermsKind.PER_UNIT and e.kind == EntryKind.PIECE_WORK:
                out.append((_month(e.date), _piece_amount(e, terms)))
    return out


def project(entries: list[Entry], parties: list[Party]) -> Projections:
    """Recompute every Party Balance and the Season summary; called inside the save transaction."""
    live = _active(entries)
    balances = {p.id: _party_balance(p, live) for p in parties}

    months: dict[str, MonthTotals] = defaultdict(MonthTotals)
    cats: dict[str, Paise] = defaultdict(int)
    sales = 0

    def add_cost(month: str, category: str, amount: Paise) -> None:
        cats[category] += amount
        m = months[month]
        m.costs_paise += amount
        m.costs_by_category[category] = m.costs_by_category.get(category, 0) + amount

    for e in live:
        if e.kind in (EntryKind.SALE, EntryKind.OTHER_INCOME):  # income side of profit
            sales += e.amount_paise
            months[_month(e.date)].sales_paise += e.amount_paise
        elif e.kind in (EntryKind.INPUT_PURCHASE, EntryKind.OTHER_EXPENSE):
            add_cost(_month(e.date), e.category or "other", e.amount_paise)
    for month, amount in _labour_accruals(live, parties):
        add_cost(month, LABOUR, amount)

    costs = sum(cats.values())
    return Projections(
        parties=balances,
        summary=SeasonSummary(
            sales_paise=sales,
            costs_paise=costs,
            profit_paise=sales - costs,
            costs_by_category=dict(cats),
            by_month=dict(months),
            dues_to_pay_paise=sum(
                b.balance_paise for b in balances.values() if b.balance_paise > 0
            ),
            dues_to_receive_paise=-sum(
                b.balance_paise for b in balances.values() if b.balance_paise < 0
            ),
        ),
    )


# --- Draft validation (feeds V-5 clarifying questions) ---

_REQUIRED: dict[EntryKind, list[str]] = {
    EntryKind.LABOUR_PAYMENT: ["party_id", "amount_paise", "date"],
    EntryKind.LABOUR_ADVANCE: ["party_id", "amount_paise", "date"],
    EntryKind.WORK_DAY: ["party_id", "attendance", "date"],
    EntryKind.PIECE_WORK: ["party_id", "qty", "unit", "rate_paise", "date"],
    EntryKind.INPUT_PURCHASE: ["category", "amount_paise", "date"],
    EntryKind.UDHAAR_REPAYMENT: ["party_id", "amount_paise", "date"],
    EntryKind.SALE: ["crop", "qty", "amount_paise", "date"],
    EntryKind.OTHER_EXPENSE: ["amount_paise", "date"],
    EntryKind.OTHER_INCOME: ["amount_paise", "date"],
    EntryKind.WORKER_TERMS: ["party_id", "terms_kind", "start_date"],
}


class DraftCheck(BaseModel):
    missing: list[str]
    problems: list[str]

    @property
    def ok(self) -> bool:
        return not self.missing and not self.problems


def validate_draft(kind: EntryKind, fields: dict, today: date) -> DraftCheck:
    required = list(_REQUIRED[kind])
    if kind == EntryKind.INPUT_PURCHASE and fields.get("credit"):
        required.append("party_id")  # udhaar needs a dealer to owe
    if kind == EntryKind.WORKER_TERMS:
        required.append("amount_paise" if fields.get("terms_kind") == "yearly" else "rate_paise")
    missing = [f for f in required if fields.get(f) in (None, "")]

    problems: list[str] = []
    amount = fields.get("amount_paise")
    if amount is not None:
        if amount <= 0:
            problems.append("amount_not_positive")
        elif amount > MAX_AMOUNT_PAISE:
            problems.append("amount_too_large")
    d = fields.get("date")
    if d is not None and (d > today or d < today - timedelta(days=DATE_WINDOW_DAYS)):
        problems.append("date_out_of_window")
    return DraftCheck(missing=missing, problems=problems)
