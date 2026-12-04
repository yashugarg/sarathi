import pytest

from sarathi.coordinator.gate import lexicon
from sarathi.domain.confirm import Decision, classify, spoken_amounts

LEX = lexicon("hi")


@pytest.mark.parametrize(
    ("said", "expected"),
    [
        ("हाँ", Decision.AFFIRM),
        ("हाँ जी", Decision.AFFIRM),
        ("हां जी, ठीक है", Decision.AFFIRM),
        ("कर दो", Decision.AFFIRM),
        ("yes", Decision.AFFIRM),
        ("नहीं", Decision.NEGATE),
        ("हाँ… नहीं", Decision.NEGATE),  # negation wins
        ("हाँ, नहीं", Decision.NEGATE),
        ("नहीं, 400 था", Decision.NEGATE),
        ("हाँ 400", Decision.NEGATE),  # a number is a correction
        ("चार सौ था", Decision.NEGATE),
        ("गलत है", Decision.NEGATE),
        ("रुको", Decision.NEGATE),
        ("अच्छा", Decision.UNCLEAR),
        ("", Decision.UNCLEAR),
        ("मुझे गेहूँ बेचना है", Decision.UNCLEAR),
    ],
)
def test_classify(said, expected):
    assert classify(said, LEX) == expected


def test_english_lexicon_classifies_the_same_way():
    en = lexicon("en")
    assert classify("yes please ok", en) == Decision.AFFIRM
    assert classify("yes no", en) == Decision.NEGATE


@pytest.mark.parametrize(
    ("said", "expected"),
    [
        ("रामू को ₹500 लिखूँ?", [50000]),
        ("500 रुपये", [50000]),
        ("चार सौ रुपये", [40000]),
        ("₹1,85,000", [18500000]),
        ("ढाई हज़ार रुपये दिए, डेढ़ सौ रुपये बाकी", [250000, 15000]),
        ("20 तारीख को 3 बोरी", []),  # dates and quantities are not money
        ("कुछ नहीं", []),
    ],
)
def test_spoken_amounts(said, expected):
    assert spoken_amounts(said, LEX) == expected


@pytest.mark.parametrize(
    ("said", "expected"),
    [
        ("हाँ पचास था", Decision.NEGATE),
        ("हाँ बीस", Decision.NEGATE),
        ("हाँ ठीक, नई", Decision.NEGATE),
        ("हाँ नहि", Decision.NEGATE),
        ("ओके", Decision.AFFIRM),
        ("ओ के", Decision.AFFIRM),
        ("हाँ लिख दो", Decision.AFFIRM),  # दो here is a verb, not a number
    ],
)
def test_lexicon_gaps_do_not_fail_open(said, expected):
    assert classify(said, LEX) == expected
