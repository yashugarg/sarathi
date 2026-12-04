"""Golden Price series. Rupee literals are hand-worked; the code receives paise."""

from datetime import date

import pytest

from sarathi.domain.prices import (
    PricePoint,
    check_sale,
    insight_facts,
    price_today,
    rank_mandis,
    trend,
)

TODAY = date(2026, 12, 3)


def pt(iso: str, modal: int, spread: int = 50) -> PricePoint:
    """Rupees in, paise out; min/max sit `spread` rupees either side of modal."""
    return PricePoint(
        date=date.fromisoformat(iso),
        min_paise=(modal - spread) * 100,
        modal_paise=modal * 100,
        max_paise=(modal + spread) * 100,
    )


# Indore soybean. Gaps: no 1 and 2 Dec reports before 2 Dec, nothing between 18 Nov and 26 Nov.
# 2026-09-03 is 91 days back and 2026-11-02 is 31 days back: both just outside a window edge.
INDORE = [
    pt("2026-09-03", 9999),
    pt("2026-09-04", 4200),
    pt("2026-10-05", 4400),
    pt("2026-11-02", 4000),
    pt("2026-11-03", 4600),
    pt("2026-11-10", 4900),
    pt("2026-11-18", 4560),
    pt("2026-11-26", 4650),
    pt("2026-11-29", 4800),
    pt("2026-11-30", 4700),
    pt("2026-12-02", 4850),
]


class TestPriceToday:
    def test_latest_is_yesterday_so_stale_with_last_known_date(self):
        p = price_today(INDORE, TODAY)
        assert p is not None
        assert p.date == date(2026, 12, 2)
        assert p.modal_paise == 485000
        assert p.stale is True

    def test_change_is_against_previous_reported_date_not_previous_day(self):
        p = price_today(INDORE, TODAY)
        assert p.prev_date == date(2026, 11, 30)  # 1 Dec was not reported
        assert p.change_paise == 15000  # 4850 - 4700
        assert p.change_pct == 3.2  # 150 / 4700 = 3.19%

    def test_reported_today_is_not_stale(self):
        p = price_today([*INDORE, pt("2026-12-03", 4900)], TODAY)
        assert p.stale is False
        assert p.change_paise == 5000

    def test_duplicate_rows_for_a_day_merge_and_never_compare_with_themselves(self):
        series = [pt("2026-12-02", 4700), pt("2026-12-03", 4900), pt("2026-12-03", 4800)]
        p = price_today(series, TODAY)
        assert p.prev_date == date(2026, 12, 2)
        assert (p.modal_paise, p.change_paise) == (480000, 10000)  # lower median of 4800/4900
        assert price_today(list(reversed(series)), TODAY) == p  # order does not matter

    def test_single_point_has_no_change(self):
        p = price_today([pt("2026-12-03", 4900)], TODAY)
        assert p.prev_date is None and p.change_paise is None and p.change_pct is None

    def test_empty_series_is_none(self):
        assert price_today([], TODAY) is None

    def test_future_points_and_unsorted_input_are_handled(self):
        series = [pt("2026-12-05", 9000), pt("2026-12-02", 4850), pt("2026-11-30", 4700)]
        p = price_today(series, TODAY)
        assert p.date == date(2026, 12, 2) and p.prev_date == date(2026, 11, 30)

    def test_min_and_max_come_through(self):
        p = price_today(INDORE, TODAY)
        assert (p.min_paise, p.max_paise) == (480000, 490000)


class TestTrend:
    def test_7_day_up(self):
        t = trend(INDORE, TODAY, 7)
        assert t.direction == "up"
        assert t.pct_change == 4.3  # 4650 -> 4850
        assert (t.high_paise, t.high_date) == (485000, date(2026, 12, 2))
        assert (t.low_paise, t.low_date) == (465000, date(2026, 11, 26))

    def test_30_day_window_excludes_day_31(self):
        t = trend(INDORE, TODAY, 30)
        assert t.pct_change == 5.4  # 4600 -> 4850, not from the 4000 on 2 Nov
        assert (t.high_paise, t.high_date) == (490000, date(2026, 11, 10))
        assert (t.low_paise, t.low_date) == (456000, date(2026, 11, 18))

    def test_90_day_window_includes_day_90_and_excludes_day_91(self):
        t = trend(INDORE, TODAY, 90)
        assert t.pct_change == 15.5  # 4200 -> 4850
        assert (t.high_paise, t.high_date) == (490000, date(2026, 11, 10))
        assert (t.low_paise, t.low_date) == (400000, date(2026, 11, 2))

    def test_down(self):
        series = [pt("2026-11-26", 5000), pt("2026-12-03", 4700)]
        t = trend(series, TODAY, 7)
        assert t.direction == "down" and t.pct_change == -6.0

    def test_small_move_is_flat(self):
        series = [pt("2026-11-26", 5000), pt("2026-12-03", 5030)]
        t = trend(series, TODAY, 7)
        assert t.direction == "flat" and t.pct_change == 0.6

    def test_one_percent_move_counts_as_direction(self):
        series = [pt("2026-11-26", 5000), pt("2026-12-03", 5050)]
        assert trend(series, TODAY, 7).direction == "up"

    def test_no_price_near_window_start_is_none_not_a_short_span(self):
        # A 2-day move must never be called a 3-month trend.
        assert trend([pt("2026-12-01", 4000), pt("2026-12-03", 4400)], TODAY, 90) is None
        assert trend([pt("2026-11-20", 4000), pt("2026-12-03", 4400)], TODAY, 7) is None

    def test_baseline_may_sit_just_before_the_window_start(self):
        t = trend([pt("2026-11-25", 4000), pt("2026-12-03", 4400)], TODAY, 7)
        assert (t.start_date, t.pct_change, t.pct_whole) == (date(2026, 11, 25), 10.0, 10)

    def test_fewer_than_two_points_in_window_is_none(self):
        assert trend([pt("2026-12-02", 4850)], TODAY, 7) is None
        assert trend([pt("2026-10-01", 4000), pt("2026-12-02", 4850)], TODAY, 7) is None
        assert trend([], TODAY, 7) is None

    def test_high_low_ties_pick_earliest_date(self):
        series = [pt("2026-11-27", 5000), pt("2026-11-28", 5000), pt("2026-12-01", 4800)]
        t = trend(series, TODAY, 7)
        assert t.high_date == date(2026, 11, 27)

    def test_half_rounds_away_from_zero(self):
        up = trend([pt("2026-11-28", 4000), pt("2026-12-01", 4002)], TODAY, 7)
        assert up.pct_change == 0.1  # 0.05% -> 0.1
        down = trend([pt("2026-11-28", 4000), pt("2026-12-01", 3998)], TODAY, 7)
        assert down.pct_change == -0.1


class TestRankMandis:
    def test_ranks_by_modal_with_gap_from_best(self):
        ranked = rank_mandis(
            {
                "dewas": price_today([pt("2026-12-03", 4730)], TODAY),
                "indore": price_today([pt("2026-12-03", 4850)], TODAY),
                "ujjain": price_today([pt("2026-12-03", 4790)], TODAY),
            }
        )
        assert [(r.mandi_id, r.gap_paise) for r in ranked] == [
            ("indore", 0),
            ("ujjain", 6000),
            ("dewas", 12000),
        ]

    def test_ties_keep_input_order(self):
        p = price_today([pt("2026-12-03", 4800)], TODAY)
        ranked = rank_mandis({"ujjain": p, "indore": p, "dewas": p})
        assert [r.mandi_id for r in ranked] == ["ujjain", "indore", "dewas"]

    def test_empty(self):
        assert rank_mandis({}) == []

    def test_stale_higher_price_ranks_after_fresh_and_has_no_gap(self):
        # M-6: Dewas's 1 Dec price is higher, but Indore reported today (4 Dec).
        today = date(2026, 12, 4)
        ranked = rank_mandis(
            {
                "dewas": price_today([pt("2026-11-28", 4800), pt("2026-12-01", 5000)], today),
                "ujjain": price_today([pt("2026-11-30", 5100)], today),
                "indore": price_today([pt("2026-11-28", 4700), pt("2026-12-04", 4800)], today),
                "sanwer": price_today([pt("2026-12-04", 4750)], today),
            }
        )
        assert [(r.mandi_id, r.gap_paise) for r in ranked] == [
            ("indore", 0),
            ("sanwer", 5000),
            ("dewas", None),
            ("ujjain", None),
        ]


class TestCheckSale:
    def test_above_modal(self):
        r = check_sale(490000, INDORE, date(2026, 11, 29))  # modal 4800
        assert (r.vs_modal_paise, r.relation, r.modal_paise) == (10000, "above", 480000)

    def test_below_modal(self):
        r = check_sale(450000, INDORE, date(2026, 11, 30))  # modal 4700
        assert (r.vs_modal_paise, r.relation) == (-20000, "below")

    def test_equal(self):
        assert check_sale(470000, INDORE, date(2026, 11, 30)).relation == "equal"

    def test_no_price_that_day_is_none_not_a_nearby_day(self):
        assert check_sale(470000, INDORE, date(2026, 12, 1)) is None


class TestInsightFacts:
    def test_picks_best_mandi_runner_up_and_gap(self):
        facts = insight_facts(
            {
                "indore": [pt("2026-11-26", 4575), pt("2026-12-03", 4850)],
                "dewas": [pt("2026-11-26", 4500), pt("2026-12-03", 4730)],
            },
            TODAY,
            7,
        )
        assert facts.trend.pct_change == 6.0
        assert (facts.best_mandi_id, facts.runner_up_mandi_id) == ("indore", "dewas")
        assert facts.gap_paise == 12000
        assert facts.best_price.date == TODAY

    def test_single_mandi_has_no_runner_up(self):
        facts = insight_facts({"indore": INDORE}, TODAY, 7)
        assert facts.runner_up_mandi_id is None and facts.gap_paise is None

    def test_none_when_best_mandi_has_no_trend(self):
        assert insight_facts({"indore": [pt("2026-12-03", 4850)]}, TODAY, 7) is None

    def test_none_when_no_series(self):
        assert insight_facts({}, TODAY, 7) is None
        assert insight_facts({"indore": []}, TODAY, 7) is None

    def test_staler_mandi_is_not_the_runner_up(self):
        today = date(2026, 12, 4)
        facts = insight_facts(
            {
                "indore": [pt("2026-11-28", 4700), pt("2026-12-04", 4800)],
                "dewas": [pt("2026-11-28", 4800), pt("2026-12-01", 5000)],
            },
            today,
            7,
        )
        assert facts.best_mandi_id == "indore" and facts.best_price.date == today
        assert facts.runner_up_mandi_id is None and facts.gap_paise is None

    def test_mandi_without_data_is_ignored(self):
        facts = insight_facts(
            {"dewas": [], "indore": [pt("2026-11-26", 4575), pt("2026-12-03", 4850)]}, TODAY, 7
        )
        assert facts.best_mandi_id == "indore" and facts.runner_up_mandi_id is None


def test_price_point_rejects_inconsistent_prices():
    with pytest.raises(ValueError):
        PricePoint(date=TODAY, min_paise=500, modal_paise=400, max_paise=600)
    with pytest.raises(ValueError):
        PricePoint(date=TODAY, min_paise=0, modal_paise=0, max_paise=0)


def test_price_point_allows_min_zero_from_agmarknet():
    p = PricePoint(date=TODAY, min_paise=0, modal_paise=480000, max_paise=500000)
    assert p.min_paise == 0


# --- pinned_points ---


class _Stored:
    def __init__(self, d, modal, variety):
        self.date, self.modal, self.variety = d, modal, variety
        self.min, self.max = modal - 100, modal + 100


def test_pinned_points_use_only_the_pinned_variety_when_two_report_the_same_day():
    from datetime import date

    from sarathi.domain.prices import pinned_points

    day = date(2026, 12, 3)
    pts = [_Stored(day, 330_000, "Sharbati"), _Stored(day, 275_000, "Lokwan")]
    assert [p.modal_paise for p in pinned_points(pts, "Lokwan")] == [275_000]
    assert [p.modal_paise for p in pinned_points(pts, "LOKWAN")] == [275_000]


def test_unpinned_series_has_no_usable_points():
    from datetime import date

    from sarathi.domain.prices import pinned_points

    assert pinned_points([_Stored(date(2026, 12, 3), 275_000, "Lokwan")], None) == []
