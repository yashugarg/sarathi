"""Party resolution (PRD H-5, HLD §10.1): Devanagari/Latin fuzzy match with aliases."""

import unicodedata
from dataclasses import dataclass
from difflib import SequenceMatcher
from typing import Literal

from sarathi.domain.ledger import Party

_HONORIFICS = {
    "जी", "भैया", "भइया", "भाई", "सेठ", "साहब", "चाचा", "काका", "दादा",
    "ji", "bhaiya", "bhaiyya", "bhai", "seth", "sahab", "saheb", "chacha", "kaka", "dada",
}  # fmt: skip

_VOWELS = {"अ": "a", "आ": "a", "इ": "i", "ई": "i", "उ": "u", "ऊ": "u", "ए": "e", "ऐ": "e",
           "ओ": "o", "औ": "o", "ऋ": "ri"}  # fmt: skip
_MATRAS = {"ा": "a", "ि": "i", "ी": "i", "ु": "u", "ू": "u", "े": "e", "ै": "e", "ो": "o",
           "ौ": "o", "ृ": "ri", "ं": "n", "ँ": "n"}  # fmt: skip
_CONS = dict(zip(
    "कखगघङचछजझञटठडढणतथदधनपफबभमयरलवशषसह",
    "k kh g gh n ch chh j jh n t th d dh n t th d dh n p ph b bh m y r l v sh sh s h".split(),
    strict=True,
))  # fmt: skip
_VIRAMA, _NUKTA = "्", "़"
_LATIN_FOLD = (("ee", "i"), ("oo", "u"), ("ph", "p"), ("f", "p"), ("w", "v"), ("z", "j"),
               ("q", "k"), ("ai", "e"), ("au", "o"))  # fmt: skip


def _devanagari_to_latin(word: str) -> str:
    out: list[str] = []
    chars = list(word)
    for i, ch in enumerate(chars):
        nxt = chars[i + 1] if i + 1 < len(chars) else ""
        if ch in _CONS:
            out.append(_CONS[ch])
            if nxt == _NUKTA:  # ड़ ढ़ ज़ फ़: close enough to their base for matching
                continue
            if nxt and (nxt in _MATRAS or nxt == _VIRAMA):
                continue
            if i + 1 < len(chars):  # inherent 'a', but not at the end of the word
                out.append("a")
        elif ch in _VOWELS:
            out.append(_VOWELS[ch])
        elif ch in _MATRAS:
            out.append(_MATRAS[ch])
    return "".join(out)


def _fold(latin: str) -> str:
    s = latin.lower()
    for a, b in _LATIN_FOLD:
        s = s.replace(a, b)
    s = s.replace("h", "")
    return "".join(c for i, c in enumerate(s) if i == 0 or c != s[i - 1])  # aa -> a


def _tokens(name: str) -> list[str]:
    words = unicodedata.normalize("NFC", name).lower().replace(".", " ").split()
    keep = [w for w in words if w not in _HONORIFICS] or words
    return [_fold(_devanagari_to_latin(w) if "ऀ" <= w[0] <= "ॿ" else w) for w in keep]


def _score(query: list[str], candidate: list[str]) -> float:
    if query == candidate:
        return 1.0
    if all(q in candidate for q in query):
        return 0.9  # "रामू" is a part of "रामू पटेल"
    return SequenceMatcher(None, " ".join(query), " ".join(candidate)).ratio()


MATCH_MIN = 0.8
TIE_MARGIN = 0.05


@dataclass(frozen=True)
class PartyMatch:
    status: Literal["found", "ambiguous", "none"]
    parties: tuple[Party, ...] = ()  # one when found, the tied candidates when ambiguous

    @property
    def party(self) -> Party | None:
        return self.parties[0] if self.status == "found" else None


def find_party(query: str, parties: list[Party]) -> PartyMatch:
    q = _tokens(query)
    scored = []
    for p in parties:
        best = max(_score(q, _tokens(n)) for n in [p.name, *p.aliases])
        if best >= MATCH_MIN:
            scored.append((best, p))
    if not scored:
        return PartyMatch("none")
    scored.sort(key=lambda sp: -sp[0])
    top = scored[0][0]
    tied = tuple(p for s, p in scored if top - s < TIE_MARGIN)
    return PartyMatch("found", tied) if len(tied) == 1 else PartyMatch("ambiguous", tied)
