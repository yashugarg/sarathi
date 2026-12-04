import pytest

from sarathi.domain.units import UnknownDistrictError, acres_to_bigha, bigha_to_acres


@pytest.mark.parametrize("district", ["Indore", "dewas", " UJJAIN ", "Shajapur", "इंदौर", "देवास"])
def test_known_districts_convert(district):
    assert bigha_to_acres(4, district) == 1.0
    assert acres_to_bigha(1, district) == 4.0


def test_unknown_district_raises_typed_error():
    with pytest.raises(UnknownDistrictError) as exc:
        bigha_to_acres(2, "Bhopal")
    assert exc.value.district == "Bhopal"
    with pytest.raises(UnknownDistrictError):
        acres_to_bigha(2, "Bhopal")
