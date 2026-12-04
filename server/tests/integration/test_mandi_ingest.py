"""Running ingest twice leaves the same documents (needs the Firestore emulator)."""

import os
from datetime import UTC, date, datetime, timedelta

import pytest
from google.cloud import firestore

from sarathi.integrations.agmarknet import load_config
from sarathi.jobs.mandi_ingest import run_ingest
from sarathi.store.firestore import FirestoreBackend

pytestmark = pytest.mark.skipif(
    not os.environ.get("FIRESTORE_EMULATOR_HOST"), reason="needs the Firestore emulator"
)

TODAY = date(2026, 12, 3)
NOW = datetime(2026, 12, 2, 22, 30, tzinfo=UTC)


def _row(day, modal):
    return {
        "market": "Indore",
        "commodity": "Wheat",
        "variety": "Lokwan",
        "arrival_date": day.strftime("%d/%m/%Y"),
        "min_price": str(modal - 100),
        "max_price": str(modal + 100),
        "modal_price": str(modal),
    }


class _Source:
    def __init__(self):
        self.rows_ = [_row(TODAY - timedelta(days=i), 2700 + i) for i in range(60)]

    async def rows(self, commodity, on=None):
        if commodity != "Wheat":
            return []
        return [r for r in self.rows_ if r["arrival_date"] == TODAY.strftime("%d/%m/%Y")]


async def _snapshot(db):
    out = {}
    for col in ("price_series", "prices_today", "mandis", "crops"):
        async for d in db.collection(col).stream():
            out[d.reference.path] = d.to_dict()
    return out


async def test_ingest_twice_gives_the_same_documents():
    db = firestore.AsyncClient(project="sarathi-516213")
    backend = FirestoreBackend(db)
    src = _Source()
    # seed history first so a variety can pin
    from sarathi.integrations.agmarknet import parse_rows
    from sarathi.jobs.mandi_ingest import upsert_prices
    from sarathi.store.service import Store

    cfg = load_config()
    obs, _ = parse_rows(src.rows_, cfg)
    await upsert_prices(Store(backend), cfg, obs, today=TODAY, now=NOW, source="agmarknet")

    await run_ingest(backend, src, cfg, NOW)
    first = await _snapshot(db)
    await run_ingest(backend, src, cfg, NOW)
    assert await _snapshot(db) == first
    assert first["prices_today/wheat"]["by_mandi"]["indore"]["modal"] == 270_000
