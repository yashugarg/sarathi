"""Land-unit conversion. Acres are the canonical stored unit (GLOSSARY: Bigha)."""

# Acres per bigha. TODO(agronomy): confirm each district's local bigha with a revenue-office
# source before Demo Day; these are placeholders of the commonly quoted Malwa value.
_BIGHA_ACRES: dict[str, float] = {
    "indore": 0.25,
    "dewas": 0.25,
    "ujjain": 0.25,
    "shajapur": 0.25,
}

_ALIASES = {
    "इंदौर": "indore",
    "देवास": "dewas",
    "उज्जैन": "ujjain",
    "शाजापुर": "shajapur",
}


class UnknownDistrictError(ValueError):
    """The district has no bigha factor; the caller turns this into a question (O-8)."""

    def __init__(self, district: str):
        super().__init__(f"no bigha factor for district {district!r}")
        self.district = district


def _factor(district: str) -> float:
    key = district.strip().lower()
    key = _ALIASES.get(key, key)
    try:
        return _BIGHA_ACRES[key]
    except KeyError:
        raise UnknownDistrictError(district) from None


def bigha_to_acres(bigha: float, district: str, factor: float | None = None) -> float:
    """`factor` is a farmer-stated acres-per-bigha; it wins over the district table (O-8)."""
    return round(bigha * (factor if factor else _factor(district)), 4)


def acres_to_bigha(acres: float, district: str) -> float:
    return round(acres / _factor(district), 4)
