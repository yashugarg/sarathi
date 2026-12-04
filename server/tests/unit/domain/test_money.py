import pytest

from sarathi.domain.money import (
    AmountParseError,
    format_inr,
    number_words,
    parse_amount,
    rupees_to_paise,
    speak_amount,
)


@pytest.mark.parametrize(
    ("paise", "expected"),
    [
        (0, "₹0"),
        (9_900, "₹99"),
        (50_000, "₹500"),
        (240_000, "₹2,400"),
        (18_500_000, "₹1,85,000"),
        (100_000_000, "₹10,00,000"),
        (9_950, "₹99.50"),
        (-50_000, "-₹500"),
        (1_000_000_000, "₹1,00,00,000"),
    ],
)
def test_format_inr(paise, expected):
    assert format_inr(paise) == expected


def test_rupees_to_paise():
    assert rupees_to_paise(500) == 50_000


@pytest.mark.parametrize(
    ("n", "hi", "en"),
    [
        (0, "शून्य", "zero"),
        (99, "निन्यानवे", "ninety-nine"),
        (500, "पाँच सौ", "five hundred"),
        (2_400, "दो हज़ार चार सौ", "two thousand four hundred"),
        (185_000, "एक लाख पचासी हज़ार", "one lakh eighty-five thousand"),
        (200_000, "दो लाख", "two lakh"),
        (1_000_000, "दस लाख", "ten lakh"),
        (10_000_000, "एक करोड़", "one crore"),
        (
            1_234_567_890,
            "एक सौ तेईस करोड़ पैंतालीस लाख सड़सठ हज़ार आठ सौ नब्बे",
            "one hundred twenty-three crore forty-five lakh sixty-seven thousand "
            "eight hundred ninety",
        ),
    ],
)
def test_number_words(n, hi, en):
    assert number_words(n, "hi") == hi
    assert number_words(n, "en") == en


def test_number_words_unsupported_locale_falls_back_to_hindi():
    assert number_words(2_400, "ta") == "दो हज़ार चार सौ"


def test_number_words_rejects_negative():
    with pytest.raises(ValueError):
        number_words(-1)


def test_speak_amount_hindi_and_english():
    assert speak_amount(240_000) == "दो हज़ार चार सौ रुपये (₹2,400)"
    assert speak_amount(240_000, "en") == "two thousand four hundred rupees (₹2,400)"
    assert speak_amount(100) == "एक रुपया (₹1)"
    assert speak_amount(100, "en") == "one rupee (₹1)"
    assert speak_amount(18_500_000, "en") == "one lakh eighty-five thousand rupees (₹1,85,000)"


def test_speak_amount_paise_and_negative():
    assert speak_amount(9_950) == "निन्यानवे रुपये और पचास पैसे (₹99.50)"
    assert speak_amount(50, "en") == "fifty paise (₹0.50)"
    assert speak_amount(0) == "शून्य रुपये (₹0)"
    assert speak_amount(-50_000, "en") == "minus five hundred rupees (-₹500)"


@pytest.mark.parametrize(
    ("text", "paise"),
    [
        ("ढाई हज़ार", 250_000),
        ("डेढ़ लाख", 15_000_000),
        ("500", 50_000),
        ("1.5 लाख", 15_000_000),
        ("₹2,400", 240_000),
        ("५०० रुपये", 50_000),
        ("दो हज़ार चार सौ", 240_000),
        ("एक लाख पचासी हज़ार", 18_500_000),
        ("सवा सौ", 12_500),
        ("डेढ़ सौ", 15_000),
        ("सवा दो सौ", 22_500),
        ("पौने दो सौ", 17_500),
        ("साढ़े तीन सौ", 35_000),
        ("साढ़े 3 हज़ार", 350_000),
        ("दो करोड़", 2_000_000_000),
        ("two thousand four hundred", 240_000),
        ("two lakh", 20_000_000),
        ("eighty-five thousand rupees", 8_500_000),
        ("दो हजार", 200_000),
        ("12.50", 1_250),
    ],
)
def test_parse_amount(text, paise):
    assert parse_amount(text) == paise


@pytest.mark.parametrize("text", ["", "रुपये", "कल आऊँगा", "पौने", "सवा हाथी", "0.001"])
def test_parse_amount_rejects(text):
    with pytest.raises(AmountParseError):
        parse_amount(text)
