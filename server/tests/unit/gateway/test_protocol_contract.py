"""Contract test: every protocol/ fixture validates against its schema and round-trips."""

import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator
from pydantic import ValidationError
from referencing import Registry, Resource

from sarathi.gateway.protocol import parse_client_message, parse_server_message

PROTOCOL = Path(__file__).resolve().parents[4] / "protocol"
FIXTURES = sorted((PROTOCOL / "fixtures").glob("*/*.json"))
CLIENT_TYPES = {
    "session.start", "session.end", "activity.start", "activity.end",
    "ui.action", "ui.speak", "image.attached", "ping",
}  # fmt: skip
CARD_TYPES = {  # HLD §8.3
    "price_today", "price_trend", "mandi_compare", "entry_confirm", "entry_saved",
    "entry_cancelled", "entry_voided", "balance", "season_summary", "month_totals",
    "entry_list", "clarify", "diagnosis", "remedy", "escalate", "roundup", "briefing",
    "profile", "notice",
}  # fmt: skip
SERVER_TYPES = {
    "session.ready", "caption", "interrupted", "turn.complete", "agent.status",
    "card", "navigate", "error", "session.closed",
}  # fmt: skip


def _load(name: str) -> dict:
    return json.loads((PROTOCOL / name).read_text())


@pytest.fixture(scope="module")
def validator() -> Draft202012Validator:
    cards, ws = _load("cards.schema.json"), _load("ws_messages.schema.json")
    registry = Registry().with_resources(
        [("cards.schema.json", Resource.from_contents(cards)),
         (cards["$id"], Resource.from_contents(cards))]
    )  # fmt: skip
    return Draft202012Validator(ws, registry=registry)


def _id(path: Path) -> str:
    return f"{path.parent.name}/{path.name}"


@pytest.mark.parametrize("path", FIXTURES, ids=_id)
def test_fixture_validates_and_round_trips(path, validator):
    data = json.loads(path.read_text())
    validator.validate(data)
    parse = parse_client_message if data["type"] in CLIENT_TYPES else parse_server_message
    assert parse(data).model_dump(mode="json", exclude_none=True) == data


def test_every_message_and_card_type_has_a_fixture():
    messages = [json.loads(p.read_text()) for p in (PROTOCOL / "fixtures" / "ws").glob("*.json")]
    assert {m["type"] for m in messages} | {"card"} == CLIENT_TYPES | SERVER_TYPES
    cards = [json.loads(p.read_text()) for p in (PROTOCOL / "fixtures" / "cards").glob("*.json")]
    assert {c["card_type"] for c in cards} == CARD_TYPES


@pytest.mark.parametrize("card_type", ["entry_confirm", "price_today"])
def test_card_fixtures_exist_in_hi_and_en(card_type):
    for loc in ("hi", "en"):
        assert (PROTOCOL / "fixtures" / "cards" / f"{card_type}.{loc}.json").exists()


def test_schema_rejects_float_money(validator):
    data = _load("fixtures/cards/entry_saved.hi.json")
    data["payload"]["amount_paise"] = 400.5
    assert not validator.is_valid(data)


def test_schema_rejects_non_ist_timestamp(validator):
    data = _load("fixtures/ws/ping.json")
    data["ts"] = "2026-11-20T01:00:00Z"
    assert not validator.is_valid(data)


def test_session_start_requires_locale(validator):
    data = _load("fixtures/ws/session.start.json")
    del data["locale"]
    assert not validator.is_valid(data)


def _card(name: str) -> dict:
    return _load(f"fixtures/cards/{name}.hi.json")


@pytest.mark.parametrize("amount", [-400, 400.0, True])
def test_pydantic_rejects_bad_paise(amount):
    data = _card("entry_saved")
    data["payload"]["amount_paise"] = amount
    with pytest.raises(ValidationError):
        parse_server_message(data)


def test_pydantic_allows_negative_only_where_signed():
    data = _card("balance")
    data["payload"]["balance_paise"] = -50000  # advance outstanding
    parse_server_message(data)


@pytest.mark.parametrize("ts", ["2026-11-20T01:00:00Z", "2026-11-20T06:30:00+00:00", "2026-11-20"])
def test_pydantic_rejects_non_ist_timestamps(ts):
    data = _load("fixtures/ws/ping.json")
    data["ts"] = ts
    with pytest.raises(ValidationError):
        parse_client_message(data)


def test_pydantic_rejects_malformed_date():
    data = _card("entry_saved")
    data["payload"]["date"] = "20/11/2026"
    with pytest.raises(ValidationError):
        parse_server_message(data)


def test_confirm_needs_card_version_in_schema_and_pydantic(validator):
    data = _load("fixtures/ws/ui.action.json")
    del data["card_version"]
    assert not validator.is_valid(data)
    with pytest.raises(ValidationError):
        parse_client_message(data)


def test_stale_confirm_fixture_carries_the_older_card_version():
    stale = _load("fixtures/ws/ui.action.stale.json")
    current = _load("fixtures/cards/entry_confirm.hi.amend.json")
    assert stale["card_id"] == current["card_id"]
    assert stale["card_version"] < current["payload"]["card_version"]
