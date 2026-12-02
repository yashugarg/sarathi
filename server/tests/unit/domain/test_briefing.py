"""Approved literals for the Insight line and the Briefing, in both locales (AD-10, M-9, P-1)."""

import re
from datetime import date
from importlib import resources

import pytest

from sarathi.domain.briefing import (
    BriefingFacts,
    Due,
    FollowUp,
    render_briefing,
    render_insight,
)
from sarathi.domain.prices import PricePoint, insight_facts, price_today, rank_mandis

TODAY = date(2026, 12, 3)

MANDI_NAMES = {
    "hi": {"indore": "इंदौर", "dewas": "देवास"},
    "en": {"indore": "Indore", "dewas": "Dewas"},
}
CROP = {"hi": "सोयाबीन", "en": "Soybean"}
FARMER = {"hi": "रमेश", "en": "Ramesh"}


def pt(iso: str, modal: int) -> PricePoint:
    return PricePoint(
        date=date.fromisoformat(iso),
        min_paise=(modal - 50) * 100,
        modal_paise=modal * 100,
        max_paise=(modal + 50) * 100,
    )


# Indore leads Dewas by ₹120 today; Indore is up 6% on the week (4575 -> 4850).
UP_TODAY = {
    "indore": [pt("2026-11-26", 4575), pt("2026-12-03", 4850)],
    "dewas": [pt("2026-11-26", 4500), pt("2026-12-03", 4730)],
}
# Reported yesterday only; Indore is down 6% on the week (5000 -> 4700), ₹50 ahead of Dewas.
DOWN_YESTERDAY = {
    "indore": [pt("2026-11-26", 5000), pt("2026-12-02", 4700)],
    "dewas": [pt("2026-11-26", 4900), pt("2026-12-02", 4650)],
}
# One mandi, last reported 28 Nov; 5000 -> 5040 is +0.8%, so flat over 30 days.
FLAT_OLD = {"indore": [pt("2026-11-03", 5000), pt("2026-11-28", 5040)]}


def insight(series, days, locale):
    facts = insight_facts(series, TODAY, days)
    return render_insight(
        facts, crop_name=CROP[locale], mandi_names=MANDI_NAMES[locale], today=TODAY, locale=locale
    )


@pytest.mark.parametrize(
    ("series", "days", "locale", "expected"),
    [
        (UP_TODAY, 7, "hi", "सोयाबीन एक हफ़्ते में 6% ऊपर, आज इंदौर देवास से ₹120 ज़्यादा"),
        (UP_TODAY, 7, "en", "Soybean up 6% in a week, today Indore is ₹120 above Dewas"),
        (DOWN_YESTERDAY, 7, "hi", "सोयाबीन एक हफ़्ते में 6% नीचे, कल इंदौर देवास से ₹50 ज़्यादा"),
        (
            DOWN_YESTERDAY,
            7,
            "en",
            "Soybean down 6% in a week, yesterday Indore was ₹50 above Dewas",
        ),
        (FLAT_OLD, 30, "hi", "सोयाबीन एक महीने में लगभग उतना ही, 28 नवंबर को इंदौर में ₹5,040"),
        (FLAT_OLD, 30, "en", "Soybean about the same in a month, on 28 November Indore was ₹5,040"),
    ],
)
def test_insight_literals(series, days, locale, expected):
    assert insight(series, days, locale) == expected


def test_insight_tie_between_mandis():
    series = {
        "indore": [pt("2026-11-26", 4500), pt("2026-12-03", 4800)],
        "dewas": [pt("2026-11-26", 4500), pt("2026-12-03", 4800)],
    }
    assert insight(series, 7, "hi") == "सोयाबीन एक हफ़्ते में 7% ऊपर, आज इंदौर और देवास का भाव बराबर"
    assert insight(series, 7, "en") == "Soybean up 7% in a week, today Indore and Dewas are level"


def test_insight_90_day_period_words():
    series = {"indore": [pt("2026-09-10", 4000), pt("2026-12-03", 4400)]}
    assert insight(series, 90, "hi").startswith("सोयाबीन तीन महीने में 10% ऊपर")
    assert insight(series, 90, "en").startswith("Soybean up 10% in 3 months")


def make_facts(series, locale, today=TODAY, *, days=7, with_insight=True, dues=(), follow_ups=()):
    ranking = rank_mandis({m: price_today(s, today) for m, s in series.items()})
    return BriefingFacts(
        today=today,
        farmer_name=FARMER[locale],
        crop_name=CROP[locale],
        mandi_names=MANDI_NAMES[locale],
        ranking=ranking,
        insight=insight_facts(series, today, days) if with_insight else None,
        dues=list(dues),
        follow_ups=list(follow_ups),
    )


RAMU_OWED = {"hi": "रामू", "en": "Ramu"}
SHYAM = {"hi": "श्यामलाल", "en": "Shyamlal"}
PLOT2 = {"hi": "प्लॉट 2", "en": "Plot 2"}

BRIEFING_HI_TODAY_FULL = (
    "सुप्रभात रमेश जी। सोयाबीन का भाव ₹4,850, इंदौर सबसे ऊपर। सोयाबीन एक हफ़्ते में 6% ऊपर। "
    "रामू को ₹2,400 देना बाक़ी है। प्लॉट 2 की फ़ोटो भेजनी है।"
)
BRIEFING_EN_TODAY_FULL = (
    "Good morning, Ramesh. Soybean is ₹4,850, highest at Indore. Soybean up 6% in a week. "
    "You owe Ramu ₹2,400. Photo pending for Plot 2."
)


@pytest.mark.parametrize(
    ("locale", "expected"), [("hi", BRIEFING_HI_TODAY_FULL), ("en", BRIEFING_EN_TODAY_FULL)]
)
def test_briefing_todays_price_with_dues_and_follow_up(locale, expected):
    facts = make_facts(
        UP_TODAY,
        locale,
        dues=[Due(party_name=RAMU_OWED[locale], amount_paise=240000, direction="farmer_owes")],
        follow_ups=[FollowUp(kind="photo", plot_name=PLOT2[locale])],
    )
    assert render_briefing(facts, locale) == expected


@pytest.mark.parametrize(
    ("locale", "expected"),
    [
        ("hi", "सुप्रभात रमेश जी। कल का भाव: इंदौर में सोयाबीन ₹4,850।"),
        ("en", "Good morning, Ramesh. Yesterday's price: Soybean ₹4,850 at Indore."),
    ],
)
def test_briefing_says_yesterday_when_data_is_from_yesterday(locale, expected):
    series = {"indore": [pt("2026-11-26", 4800), pt("2026-12-02", 4850)]}
    assert render_briefing(make_facts(series, locale, with_insight=False), locale) == expected


def test_briefing_yesterday_with_several_mandis():
    facts = make_facts(DOWN_YESTERDAY, "hi", with_insight=False)
    assert render_briefing(facts, "hi") == "सुप्रभात रमेश जी। कल का भाव: सोयाबीन ₹4,700, इंदौर सबसे ऊपर।"
    facts = make_facts(DOWN_YESTERDAY, "en", with_insight=False)
    assert (
        render_briefing(facts, "en")
        == "Good morning, Ramesh. Yesterday's price: Soybean ₹4,700, highest at Indore."
    )


@pytest.mark.parametrize(
    ("locale", "expected"),
    [
        (
            "hi",
            "सुप्रभात रमेश जी। सोयाबीन का आख़िरी भाव 28 नवंबर का है, इंदौर में ₹4,850। "
            "रामू को ₹2,400 देना बाक़ी है। श्यामलाल से ₹1,85,000 लेना बाक़ी है।",
        ),
        (
            "en",
            "Good morning, Ramesh. The last Soybean price was on 28 November: ₹4,850 at Indore. "
            "You owe Ramu ₹2,400. Shyamlal owes you ₹1,85,000.",
        ),
    ],
)
def test_briefing_older_price_states_its_date_plainly(locale, expected):
    series = {"indore": [pt("2026-11-20", 4700), pt("2026-11-28", 4850)]}
    facts = make_facts(
        series,
        locale,
        with_insight=False,
        dues=[
            Due(party_name=RAMU_OWED[locale], amount_paise=240000, direction="farmer_owes"),
            Due(party_name=SHYAM[locale], amount_paise=18500000, direction="owed_to_farmer"),
        ],
    )
    assert render_briefing(facts, locale) == expected


@pytest.mark.parametrize(
    ("locale", "expected"),
    [
        ("hi", "सुप्रभात रमेश जी। सोयाबीन का भाव अभी नहीं मिला।"),
        ("en", "Good morning, Ramesh. No Soybean price is available yet."),
    ],
)
def test_briefing_with_no_price_data_says_so(locale, expected):
    assert render_briefing(make_facts({"indore": []}, locale), locale) == expected


def test_briefing_reads_at_most_two_dues_and_two_follow_ups():
    dues = [
        Due(party_name=f"P{i}", amount_paise=10000 * i, direction="farmer_owes") for i in (1, 2, 3)
    ]
    follow_ups = [FollowUp(kind="photo", plot_name=f"Plot {i}") for i in (1, 2, 3)]
    text = render_briefing(make_facts({"indore": []}, "en", dues=dues, follow_ups=follow_ups), "en")
    assert "P1" in text and "P2" in text and "P3" not in text
    assert "Plot 2" in text and "Plot 3" not in text


def test_unknown_locale_fails_loud():
    with pytest.raises(FileNotFoundError):
        render_briefing(make_facts(UP_TODAY, "en"), "fr")


# M-9: information only. Nothing here may read as advice to sell, hold or wait.
BANNED = {
    "hi": ["बेच", "बेचें", "बेचिए", "रोक लो", "रोक लें", "रुकिए", "रुकें", "इंतज़ार", "सही समय",
           "गारंटी", "पक्का", "सलाह", "खरीद", "मुनाफ़ा", "फ़ायदा"],
    "en": ["sell", "hold", "wait", "should", "best time", "right time", "guarantee", "advise",
           "recommend", "buy", "profit"],
}  # fmt: skip


def all_rendered(locale):
    series_sets = [UP_TODAY, DOWN_YESTERDAY, FLAT_OLD]
    out = [insight(s, d, locale) for s, d in [(UP_TODAY, 7), (DOWN_YESTERDAY, 7), (FLAT_OLD, 30)]]
    out += [render_briefing(make_facts(s, locale, days=30), locale) for s in series_sets]
    out.append(render_briefing(make_facts({"indore": []}, locale), locale))
    return out


@pytest.mark.parametrize("locale", ["hi", "en"])
def test_no_advice_phrases_in_templates_or_output(locale):
    raw = resources.files("sarathi.i18n").joinpath(locale, "briefing.yaml").read_text("utf-8")
    haystack = " ".join([raw, *all_rendered(locale)]).lower()
    found = [w for w in BANNED[locale] if re.search(re.escape(w.lower()), haystack)]
    assert found == []
