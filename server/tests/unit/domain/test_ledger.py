from datetime import date
from decimal import Decimal

from sarathi.domain.ledger import (
    Entry,
    EntryKind,
    EntryStatus,
    Party,
    PartyKind,
    project,
    validate_draft,
)
from sarathi.domain.workers import Attendance, TermsKind, WorkerTerms

D = date(2026, 11, 10)
TODAY = date(2026, 11, 20)


def worker(pid, name, **terms):
    return Party(
        id=pid,
        name=name,
        kind=PartyKind.LABOURER,
        terms=WorkerTerms(start_date=date(2026, 11, 1), **terms),
    )


def e(id, kind, **kw):
    return Entry(id=id, kind=kind, date=kw.pop("date", D), **kw)


def test_ramu_daily_8_days_advance_corrected():
    ramu = worker("ramu", "Ramu", kind=TermsKind.DAILY, rate_paise=30000)
    entries = [
        e(f"w{i}", EntryKind.WORK_DAY, party_id="ramu", attendance=Attendance.PRESENT)
        for i in range(8)
    ]
    entries += [
        e(
            "a1",
            EntryKind.LABOUR_ADVANCE,
            party_id="ramu",
            amount_paise=50000,
            status=EntryStatus.VOIDED,
        ),
        e("a2", EntryKind.LABOUR_ADVANCE, party_id="ramu", amount_paise=40000),
    ]
    b = project(entries, [ramu]).parties["ramu"]
    # 8 x 300 = 2,400 earned; 400 paid (the 500 was voided) -> owes 2,000
    assert (b.earned_paise, b.paid_paise, b.balance_paise) == (240000, 40000, 200000)


def test_half_day_and_leave():
    ramu = worker("ramu", "Ramu", kind=TermsKind.DAILY, rate_paise=30000)
    entries = [
        e("1", EntryKind.WORK_DAY, party_id="ramu", attendance=Attendance.PRESENT),
        e("2", EntryKind.WORK_DAY, party_id="ramu", attendance=Attendance.HALF),
        e("3", EntryKind.WORK_DAY, party_id="ramu", attendance=Attendance.LEAVE),
    ]
    assert project(entries, [ramu]).parties["ramu"].earned_paise == 45000


def test_advance_exceeding_earnings_is_negative_balance():
    ramu = worker("ramu", "Ramu", kind=TermsKind.DAILY, rate_paise=30000)
    entries = [e("a", EntryKind.LABOUR_ADVANCE, party_id="ramu", amount_paise=50000)]
    p = project(entries, [ramu])
    assert p.parties["ramu"].balance_paise == -50000
    assert p.summary.dues_to_receive_paise == 50000
    assert p.summary.dues_to_pay_paise == 0


def test_yearly_shyam_leave_does_not_change_balance():
    shyam = worker("shyam", "Shyam", kind=TermsKind.YEARLY, amount_paise=60_000_00)
    entries = [
        e("p", EntryKind.LABOUR_PAYMENT, party_id="shyam", amount_paise=22_000_00),
        e("l", EntryKind.WORK_DAY, party_id="shyam", attendance=Attendance.LEAVE),
    ]
    assert project(entries, [shyam]).parties["shyam"].balance_paise == 38_000_00


def test_per_unit_geeta_40kg_at_5():
    geeta = worker("geeta", "Geeta", kind=TermsKind.PER_UNIT, rate_paise=500, unit="kg")
    entries = [e("pw", EntryKind.PIECE_WORK, party_id="geeta", qty=Decimal(40))]
    assert project(entries, [geeta]).parties["geeta"].earned_paise == 20000


def test_dealer_udhaar_net_of_repayment():
    dealer = Party(id="d", name="Dealer", kind=PartyKind.DEALER)
    entries = [
        e(
            "b",
            EntryKind.INPUT_PURCHASE,
            party_id="d",
            category="fertiliser",
            amount_paise=2700_00,
            credit=True,
        ),
        e("r", EntryKind.UDHAAR_REPAYMENT, party_id="d", amount_paise=1000_00),
    ]
    assert project(entries, [dealer]).parties["d"].balance_paise == 1700_00


def test_season_summary_costs_by_category_excluding_voided():
    ramu = worker("ramu", "Ramu", kind=TermsKind.DAILY, rate_paise=30000)
    entries = [
        e("s", EntryKind.SALE, amount_paise=50_000_00),
        e("sv", EntryKind.SALE, amount_paise=9_999_00, status=EntryStatus.VOIDED),
        e("i", EntryKind.INPUT_PURCHASE, category="fertiliser", amount_paise=2700_00, credit=True),
        e("o", EntryKind.OTHER_EXPENSE, amount_paise=500_00),
        e("w1", EntryKind.WORK_DAY, party_id="ramu", attendance=Attendance.PRESENT),
        e("w2", EntryKind.WORK_DAY, party_id="ramu", attendance=Attendance.PRESENT),
        e("pay", EntryKind.LABOUR_PAYMENT, party_id="ramu", amount_paise=600_00),
    ]
    s = project(entries, [ramu]).summary
    # labour counts as earned (2 x 300), not as the 600 paid
    assert s.costs_by_category == {"fertiliser": 2700_00, "other": 500_00, "labour": 600_00}
    assert s.costs_paise == 3800_00
    assert s.sales_paise == 50_000_00
    assert s.profit_paise == 46_200_00
    assert s.by_month["2026-11"].costs_paise == 3800_00
    assert s.by_month["2026-11"].sales_paise == 50_000_00


def test_other_income_and_other_expense_move_profit():
    entries = [
        e("s", EntryKind.SALE, amount_paise=10_000_00),
        e("oi", EntryKind.OTHER_INCOME, amount_paise=1_500_00),
        e("oe", EntryKind.OTHER_EXPENSE, category="diesel", amount_paise=1_200_00),
    ]
    s = project(entries, []).summary
    assert s.sales_paise == 11_500_00  # income side: sale + other income
    assert s.costs_by_category == {"diesel": 1_200_00}
    assert s.profit_paise == 10_300_00
    assert s.by_month["2026-11"].sales_paise == 11_500_00


def test_labour_accrual_for_piece_and_yearly():
    geeta = worker("g", "Geeta", kind=TermsKind.PER_UNIT, rate_paise=500, unit="kg")
    shyam = worker("s", "Shyam", kind=TermsKind.YEARLY, amount_paise=60_000_00)
    entries = [e("pw", EntryKind.PIECE_WORK, party_id="g", qty=Decimal(40))]
    s = project(entries, [geeta, shyam]).summary
    assert s.costs_by_category["labour"] == 200_00 + 60_000_00


def test_party_without_terms_earns_nothing():
    p = Party(id="x", name="X", kind=PartyKind.LABOURER)
    entries = [e("a", EntryKind.LABOUR_PAYMENT, party_id="x", amount_paise=100_00)]
    assert project(entries, [p]).parties["x"].balance_paise == -100_00


def test_odd_rate_half_day_rounds_up():
    p = worker("x", "X", kind=TermsKind.DAILY, rate_paise=30001)
    entries = [e("1", EntryKind.WORK_DAY, party_id="x", attendance=Attendance.HALF)]
    assert project(entries, [p]).parties["x"].earned_paise == 15001


# --- validation ---


def test_missing_fields_per_kind():
    c = validate_draft(EntryKind.LABOUR_PAYMENT, {"date": D}, TODAY)
    assert c.missing == ["party_id", "amount_paise"]
    assert not c.ok


def test_complete_draft_is_ok():
    c = validate_draft(
        EntryKind.LABOUR_ADVANCE, {"party_id": "r", "amount_paise": 500_00, "date": D}, TODAY
    )
    assert c.ok


def test_credit_purchase_needs_dealer():
    f = {"category": "fertiliser", "amount_paise": 2700_00, "date": D, "credit": True}
    assert validate_draft(EntryKind.INPUT_PURCHASE, f, TODAY).missing == ["party_id"]
    assert validate_draft(EntryKind.INPUT_PURCHASE, {**f, "credit": False}, TODAY).ok


def test_worker_terms_requires_amount_by_kind():
    base = {"party_id": "r", "start_date": D}
    y = validate_draft(EntryKind.WORKER_TERMS, {**base, "terms_kind": "yearly"}, TODAY)
    d = validate_draft(EntryKind.WORKER_TERMS, {**base, "terms_kind": "daily"}, TODAY)
    assert y.missing == ["amount_paise"]
    assert d.missing == ["rate_paise"]


def test_amount_and_date_problems():
    f = {"party_id": "r", "amount_paise": 0, "date": date(2027, 1, 1)}
    c = validate_draft(EntryKind.LABOUR_PAYMENT, f, TODAY)
    assert c.problems == ["amount_not_positive", "date_out_of_window"]
    big = validate_draft(
        EntryKind.OTHER_EXPENSE, {"amount_paise": 10_00_001_00, "date": date(2020, 1, 1)}, TODAY
    )
    assert big.problems == ["amount_too_large", "date_out_of_window"]


def test_entry_keeps_crop_unit_plot_mandi_season():
    entry = e(
        "s",
        EntryKind.SALE,
        crop="soybean",
        unit="qtl",
        plot_id="p1",
        mandi_id="indore",
        season_id="kharif-2026",
        amount_paise=1,
    )
    back = Entry.model_validate(entry.model_dump())
    assert (back.crop, back.unit, back.plot_id, back.mandi_id, back.season_id) == (
        "soybean",
        "qtl",
        "p1",
        "indore",
        "kharif-2026",
    )
