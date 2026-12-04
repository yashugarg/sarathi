"""Integer-paise money: formatting, number words, spoken-amount parsing (H-18, NF-22, NF-24)."""

import re
import unicodedata
from fractions import Fraction

Paise = int  # integer paise end to end; formatted only at the edge

FALLBACK_LOCALE = "hi"


class AmountParseError(ValueError):
    """The phrase is not an amount we can read; the caller asks the farmer again."""


def rupees_to_paise(rupees: int) -> Paise:
    return rupees * 100


def format_inr(paise: Paise) -> str:
    """₹1,85,000 Indian grouping; paise shown only when non-zero (₹99.50)."""
    sign = "-" if paise < 0 else ""
    rupees, rem = divmod(abs(paise), 100)
    digits = str(rupees)
    if len(digits) > 3:
        head, tail = digits[:-3], digits[-3:]
        pairs = []
        while len(head) > 2:
            pairs.insert(0, head[-2:])
            head = head[:-2]
        digits = ",".join([head, *pairs, tail])
    frac = f".{rem:02d}" if rem else ""
    return f"{sign}₹{digits}{frac}"


_HI_0_99 = (
    "शून्य एक दो तीन चार पाँच छह सात आठ नौ दस ग्यारह बारह तेरह चौदह पंद्रह सोलह सत्रह अठारह उन्नीस "
    "बीस इक्कीस बाईस तेईस चौबीस पच्चीस छब्बीस सत्ताईस अट्ठाईस उनतीस तीस "
    "इकतीस बत्तीस तैंतीस चौंतीस पैंतीस छत्तीस सैंतीस अड़तीस उनतालीस चालीस "
    "इकतालीस बयालीस तैंतालीस चौवालीस पैंतालीस छियालीस सैंतालीस अड़तालीस उनचास पचास "
    "इक्यावन बावन तिरपन चौवन पचपन छप्पन सत्तावन अट्ठावन उनसठ साठ "
    "इकसठ बासठ तिरसठ चौंसठ पैंसठ छियासठ सड़सठ अड़सठ उनहत्तर सत्तर "
    "इकहत्तर बहत्तर तिहत्तर चौहत्तर पचहत्तर छिहत्तर सतहत्तर अठहत्तर उनासी अस्सी "
    "इक्यासी बयासी तिरासी चौरासी पचासी छियासी सतासी अट्ठासी नवासी नब्बे "
    "इक्यानवे बानवे तिरानवे चौरानवे पंचानवे छियानवे सत्तानवे अट्ठानवे निन्यानवे"
).split()

_EN_0_19 = (
    "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen "
    "fifteen sixteen seventeen eighteen nineteen"
).split()
_EN_TENS = "_ _ twenty thirty forty fifty sixty seventy eighty ninety".split()

_HI_UNITS = {"crore": "करोड़", "lakh": "लाख", "thousand": "हज़ार", "hundred": "सौ"}


def _en_0_99(n: int) -> str:
    if n < 20:
        return _EN_0_19[n]
    tens, ones = divmod(n, 10)
    return _EN_TENS[tens] + (f"-{_EN_0_19[ones]}" if ones else "")


def _supported(locale: str) -> str:
    return locale if locale in ("hi", "en") else FALLBACK_LOCALE


def _two_digit(n: int, locale: str) -> str:
    return _HI_0_99[n] if locale == "hi" else _en_0_99(n)


def _unit_word(unit: str, locale: str) -> str:
    return _HI_UNITS[unit] if locale == "hi" else unit


def number_words(n: int, locale: str = FALLBACK_LOCALE) -> str:
    """Whole number in words, Indian system (lakh/crore). Unsupported locales fall back to hi."""
    if n < 0:
        raise ValueError("number_words takes a non-negative number")
    locale = _supported(locale)
    if n == 0:
        return _two_digit(0, locale)
    parts: list[str] = []
    crore, rest = divmod(n, 10_000_000)
    if crore:
        parts += [number_words(crore, locale), _unit_word("crore", locale)]
    for size, unit in ((100_000, "lakh"), (1000, "thousand")):
        group, rest = divmod(rest, size)
        if group:
            parts += [_two_digit(group, locale), _unit_word(unit, locale)]
    hundreds, below = divmod(rest, 100)
    if hundreds:
        parts += [_two_digit(hundreds, locale), _unit_word("hundred", locale)]
    if below:
        parts.append(_two_digit(below, locale))
    return " ".join(parts)


def speak_amount(paise: Paise, locale: str = FALLBACK_LOCALE) -> str:
    """Words plus digits for read-back: 'दो हज़ार चार सौ रुपये (₹2,400)'."""
    locale = _supported(locale)
    hi = locale == "hi"
    rupees, pa = divmod(abs(paise), 100)
    one = rupees == 1
    if hi:
        rupee_word = "रुपया" if one else "रुपये"
        paise_word, joiner, minus = "पैसे", "और", "ऋण "
    else:
        rupee_word = "rupee" if one else "rupees"
        paise_word, joiner, minus = "paise", "and", "minus "
    words = f"{number_words(rupees, locale)} {rupee_word}" if rupees or not pa else ""
    if pa:
        pa_words = f"{number_words(pa, locale)} {paise_word}"
        words = f"{words} {joiner} {pa_words}" if words else pa_words
    return f"{minus if paise < 0 else ''}{words} ({format_inr(paise)})"


def _norm(s: str) -> str:
    # NFC decomposes nukta letters (ज़, ड़, ढ़) consistently for table keys and input alike
    return unicodedata.normalize("NFC", s).lower()


_WORD_VALUES: dict[str, int] = {_norm(w): i for i, w in enumerate(_HI_0_99)}
_WORD_VALUES.update({_en_0_99(i): i for i in range(100)})
_WORD_VALUES[_norm("पांच")] = 5

_MULTIPLIERS = {
    _norm("सौ"): 100,
    _norm("हज़ार"): 1000,
    _norm("हजार"): 1000,
    _norm("लाख"): 100_000,
    _norm("करोड़"): 10_000_000,
    "hundred": 100,
    "thousand": 1000,
    "lakh": 100_000,
    "lac": 100_000,
    "crore": 10_000_000,
}

_FRACTIONS = {_norm("डेढ़"): Fraction(3, 2), _norm("ढाई"): Fraction(5, 2)}
# सवा/पौने/साढ़े + number: x + 1/4, x - 1/4, x + 1/2
_OFFSETS = {
    _norm("सवा"): Fraction(1, 4),
    _norm("पौने"): Fraction(-1, 4),
    _norm("साढ़े"): Fraction(1, 2),
}
_FILLER = {_norm(w) for w in ("रुपये", "रुपया", "रुपए", "रूपये", "और", "rupees", "rupee", "rs", "and")}

_DIGIT_CHARS = "0123456789०१२३४५६७८९"
_TOKEN = re.compile(r"[0-9०-९][0-9०-९,]*(?:\.[0-9०-९]+)?|[^\s0-9०-९₹,]+")


def _numeral(tok: str) -> Fraction:
    return Fraction(tok.translate(str.maketrans("०१२३४५६७८९", "0123456789")).replace(",", ""))


def parse_amount(text: str) -> Paise:
    """Spoken amount, already transcribed as digits or words, to paise.

    '500' -> 50000, 'ढाई हज़ार' -> 250000, 'डेढ़ लाख' -> 15000000, '1.5 लाख' -> 15000000.
    """
    tokens = _TOKEN.findall(_norm(text.replace("-", " ")))
    total = Fraction(0)
    current = Fraction(0)
    seen = False
    i = 0
    while i < len(tokens):
        tok = tokens[i]
        i += 1
        if tok[0] in _DIGIT_CHARS:
            current += _numeral(tok)
        elif tok in _FILLER:
            continue
        elif tok in _FRACTIONS:
            current += _FRACTIONS[tok]
        elif tok in _OFFSETS:
            nxt = tokens[i] if i < len(tokens) else ""
            if nxt in _WORD_VALUES:
                base = Fraction(_WORD_VALUES[nxt])
            elif nxt and nxt[0] in _DIGIT_CHARS:
                base = _numeral(nxt)
            elif nxt in _MULTIPLIERS and tok == _norm("सवा"):
                i -= 1  # "सवा सौ": 1.25 x 100
                base = Fraction(1)
            else:
                raise AmountParseError(f"{tok!r} needs a number after it in {text!r}")
            i += 1
            current += base + _OFFSETS[tok]
        elif tok in _WORD_VALUES:
            current += _WORD_VALUES[tok]
        elif tok in _MULTIPLIERS:
            current = (current or 1) * _MULTIPLIERS[tok]
            if _MULTIPLIERS[tok] >= 1000:
                total, current = total + current, Fraction(0)
        else:
            raise AmountParseError(f"cannot read {tok!r} in {text!r}")
        seen = True
    if not seen:
        raise AmountParseError(f"no amount in {text!r}")
    paise = (total + current) * 100
    if paise.denominator != 1:
        raise AmountParseError(f"{text!r} is not a whole number of paise")
    return int(paise)
