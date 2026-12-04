import json
from pathlib import Path

from sarathi.integrations.agmarknet import load_config, parse_rows

FIXTURE = Path(__file__).parents[2] / "fixtures" / "agmarknet" / "wheat_2026-12-03.json"


def _records():
    return json.loads(FIXTURE.read_text())["records"]


def test_maps_market_and_commodity_names_to_ids_and_rupees_to_paise():
    obs, _ = parse_rows(_records(), load_config())
    indore = [o for o in obs if o.mandi_id == "indore" and o.variety == "Lokwan"]
    assert len(indore) == 1
    o = indore[0]
    assert (o.crop_id, o.date.isoformat()) == ("wheat", "2026-12-03")
    assert (o.min_paise, o.modal_paise, o.max_paise) == (260_000, 275_000, 290_000)


def test_rows_for_untracked_markets_are_ignored_and_bad_rows_rejected():
    obs, rejected = parse_rows(_records(), load_config())
    assert "bhopal" not in {o.mandi_id for o in obs}
    # min > max, zero modal, unparseable date
    assert rejected == 3


def test_same_day_duplicates_keep_the_last_row():
    obs, _ = parse_rows(_records(), load_config())
    dewas = [o for o in obs if o.mandi_id == "dewas"]
    assert len(dewas) == 1
    assert dewas[0].modal_paise == 271_000


def test_each_variety_is_kept_as_its_own_observation():
    obs, _ = parse_rows(_records(), load_config())
    assert {o.variety for o in obs if o.mandi_id == "indore"} == {"Lokwan", "Sharbati"}


def _row(**over):
    base = {
        "market": "Indore",
        "commodity": "Wheat",
        "variety": "Lokwan",
        "arrival_date": "03/12/2026",
        "min_price": "2600",
        "max_price": "2900",
        "modal_price": "2750",
    }
    return {**base, **over}


def test_min_price_zero_is_accepted_but_zero_modal_is_not():
    obs, rejected = parse_rows([_row(min_price="0")], load_config())
    assert (obs[0].min_paise, obs[0].modal_paise, rejected) == (0, 275_000, 0)
    assert parse_rows([_row(modal_price="0")], load_config()) == ([], 1)


def test_variety_spelling_is_normalised_to_the_config_spelling():
    obs, _ = parse_rows([_row(variety="LOKWAN"), _row(variety="mill quality")], load_config())
    assert {o.variety for o in obs} == {"Lokwan", "Mill Quality"}


def test_api_field_keys_in_resource_style_are_normalised():
    row = {
        "Market": "Indore",
        "Commodity": "Wheat",
        "Variety": "Lokwan",
        "Arrival_Date": "03/12/2026",
        "Min_x0020_Price": "2600",
        "Max_x0020_Price": "2900",
        "Modal_x0020_Price": "2750",
    }
    obs, rejected = parse_rows([row], load_config())
    assert (len(obs), rejected, obs[0].modal_paise) == (1, 0, 275_000)
