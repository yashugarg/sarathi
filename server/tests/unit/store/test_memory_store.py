from datetime import UTC, datetime

import pytest

from sarathi.domain.ledger import EntryKind
from sarathi.store.memory import memory_store
from sarathi.store.models import Draft, Farmer
from tests.store_contract import *  # noqa: F403


@pytest.fixture
def store():
    return memory_store()


async def test_stored_datetimes_are_real_and_worker_terms_kept(store):
    now = datetime(2026, 11, 20, 9, 0, tzinfo=UTC)
    await store.put_farmer(Farmer(id="f", name="S"))
    d = Draft(
        id="t1",
        farmer_id="f",
        kind=EntryKind.WORKER_TERMS,
        fields={
            "date": "2026-11-01",
            "party_id": "g",
            "terms_kind": "daily",
            "rate_paise": 30000,
            "start_date": "2026-11-01",
        },
    )
    await store.put_draft(d, now)
    await store.confirm_draft("f", "t1", now)
    docs = store._b._docs
    assert isinstance(docs["farmers/f/drafts/t1"]["expires_at"], datetime)
    entry = next(v for k, v in docs.items() if k.startswith("farmers/f/entries/"))
    assert (entry["terms_kind"], entry["start_date"]) == ("daily", "2026-11-01")
