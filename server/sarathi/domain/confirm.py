"""Spoken-turn classification for the confirm gate and the spoken-number check (HLD §9.2, §9.4).

Deliberately a boring word list: negation wins, any number counts as a correction. The word
lists come from `i18n/<locale>/confirm.yaml`, loaded by the caller (domain stays I/O-free).
"""

import unicodedata
from enum import StrEnum

from pydantic import BaseModel

from sarathi.domain.money import AmountParseError, Paise, parse_amount

_MAX_SPAN = 8  # tokens in one spoken amount, e.g. "एक लाख पचासी हज़ार रुपये"


class Lexicon(BaseModel):
    affirm: list[str]
    negate: list[str]
    number_words: list[str]  # amounts said in words; digits are detected without a list
    rupee_words: list[str]  # marks a spoken number as money (not a date or a quantity)


class Decision(StrEnum):
    AFFIRM = "affirm"
    NEGATE = "negate"  # includes corrections such as "नहीं, 400 था"
    UNCLEAR = "unclear"


def _tokens(text: str) -> list[str]:
    text = unicodedata.normalize("NFC", text).lower()
    out: list[str] = []
    for i, ch in enumerate(text):
        cat = unicodedata.category(ch)
        between_digits = (
            ch in ".," and 0 < i < len(text) - 1 and text[i - 1].isdigit() and text[i + 1].isdigit()
        )
        if between_digits:
            out.append("" if ch == "," else ch)  # "1,85,000" -> "185000", "1.5" stays
        elif cat[0] in "PSZC":
            out.append(f" {ch} " if ch == "₹" else " ")
        else:
            out.append(ch)
    return "".join(out).split()


def _has_phrase(tokens: list[str], phrases: list[str]) -> bool:
    padded = f" {' '.join(tokens)} "
    return any(f" {' '.join(_tokens(p))} " in padded for p in phrases)


def _is_number(token: str, words: set[str]) -> bool:
    if token in words or any(c.isdigit() for c in token):
        return True
    try:
        parse_amount(token)  # plain numerals such as पचास or twenty
    except AmountParseError:
        return False
    return True


def classify(text: str, lexicon: Lexicon) -> Decision:
    tokens = _tokens(text)
    if _has_phrase(tokens, lexicon.negate):
        return Decision.NEGATE
    # Affirm phrases are removed first: "कर दो" holds the numeral दो but is not a number.
    rest = f" {' '.join(tokens)} "
    for phrase in sorted(lexicon.affirm, key=len, reverse=True):
        rest = rest.replace(f" {' '.join(_tokens(phrase))} ", " ")
    words = {_norm(w) for w in lexicon.number_words}
    if any(_is_number(t, words) for t in rest.split()):
        return Decision.NEGATE  # "हाँ पचास था" is a correction, not a yes
    if _has_phrase(tokens, lexicon.affirm):
        return Decision.AFFIRM
    return Decision.UNCLEAR


def _norm(word: str) -> str:
    return unicodedata.normalize("NFC", word).lower()


def spoken_amounts(text: str, lexicon: Lexicon) -> list[Paise]:
    """Rupee amounts said in `text` (digits or words), for the spoken-number check.

    Only numbers tied to a rupee word or ₹ count, so dates and quantities are ignored.
    """
    tokens = _tokens(text)
    rupee = {_norm(w) for w in lexicon.rupee_words} | {"₹"}
    found: list[Paise] = []
    i = 0
    while i < len(tokens):
        if tokens[i] in rupee:
            i += 1
            continue
        window = tokens[i : i + _MAX_SPAN + 1]
        marker = next((k for k, t in enumerate(window) if t in rupee), None)
        if i > 0 and tokens[i - 1] == "₹":
            ends = range(min(len(window), _MAX_SPAN), 0, -1)  # "₹ 1 लाख": longest span wins
        elif marker:
            ends = range(marker, marker + 1)  # "चार सौ रुपये": the span stops at the word
        else:
            ends = range(0)
        for n in ends:
            try:
                found.append(parse_amount(" ".join(window[:n])))
            except AmountParseError:
                continue
            i += n
            break
        else:
            i += 1
    return found
