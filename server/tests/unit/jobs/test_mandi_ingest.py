import asyncio
import json
from datetime import UTC, date, datetime, timedelta
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from sarathi.admin.auth import require_scheduler
from sarathi.domain.prices import pinned_points
from sarathi.integrations.agmarknet import SnapshotSource, load_config
from sarathi.integrations.fcm import FakePush
from sarathi.jobs.backfill import rows_from_csv, run_backfill
from sarathi.jobs.mandi_ingest import (
    get_backend,
    get_now,
    get_push,
    get_row_source,
    run_ingest,
)
from sarathi.main import create_app
from sarathi.store.memory import MemoryBackend
from sarathi.store.service import Store

FIXTURES = Path(__file__).parents[2] / "fixtures" / "agmarknet"
TODAY = date(2026, 12, 3)
# 04:00 IST on 3 Dec, so the IST date is 3 Dec
NOW = datetime(2026, 12, 2, 22, 30, tzinfo=UTC)
CFG = load_config()


def raw(market, variety, day, modal, commodity="Wheat"):
    return {
        "market": market,
        "commodity": commodity,
        "variety": variety,
        "arrival_date": day.strftime("%d/%m/%Y"),
        "min_price": str(modal - 100),
        "max_price": str(modal + 100),
        "modal_price": str(modal),
    }


class FakeSource:
    """Stands in for data.gov.in at the integrations seam: rows by (commodity, day or latest)."""

    def __init__(self, rows):
        self._rows = rows

    async def rows(self, commodity, on=None):
        mine = [r for r in self._rows if r["commodity"] == commodity]
        if on is None:
            days = {r["arrival_date"] for r in mine}
            if not days:
                return []
            on_s = max(days, key=lambda d: datetime.strptime(d, "%d/%m/%Y"))
        else:
            on_s = on.strftime("%d/%m/%Y")
        return [r for r in mine if r["arrival_date"] == on_s]


def history(days, *, variety="Lokwan", end=TODAY - timedelta(days=1), market="Indore", base=2700):
    return [raw(market, variety, end - timedelta(days=i), base + i) for i in range(days)]


@pytest.fixture
def backend():
    return MemoryBackend()


async def preload(backend, rows):
    """Earlier days, as a backfill would have left them."""
    await run_backfill(backend, FakeSource(rows), CFG, NOW, 90)


async def test_ingest_writes_series_and_prices_today(backend):
    await preload(backend, history(60))
    result = await run_ingest(backend, FakeSource([raw("Indore", "Lokwan", TODAY, 2750)]), CFG, NOW)
    store = Store(backend)
    assert result["status"] == "ok"
    series = await store.get_price_series("wheat", "indore")
    assert series.variety == "Lokwan" and series.last_date == TODAY
    today = await store.get_prices_today("wheat")
    p = today.by_mandi["indore"]
    assert (p.date, p.modal, p.prev_modal, today.as_of) == (TODAY, 275_000, 270_000, TODAY)


async def test_ingest_twice_gives_the_same_documents(backend):
    await preload(backend, history(60))
    source = FakeSource([raw("Indore", "Lokwan", TODAY, 2750)])
    await run_ingest(backend, source, CFG, NOW)
    first = json.dumps(backend._docs, default=str, sort_keys=True)
    await run_ingest(backend, source, CFG, NOW)
    assert json.dumps(backend._docs, default=str, sort_keys=True) == first


async def test_mixed_varieties_use_only_the_pinned_variety(backend):
    await preload(backend, history(60) + history(60, variety="Sharbati", base=3300))
    today_rows = [raw("Indore", "Lokwan", TODAY, 2750), raw("Indore", "Sharbati", TODAY, 3300)]
    await run_ingest(backend, FakeSource(today_rows), CFG, NOW)
    store = Store(backend)
    series = await store.get_price_series("wheat", "indore")
    assert series.variety == "Lokwan"
    assert any(p.variety == "Sharbati" for p in series.points)  # stored, unused
    assert (
        max(p.modal_paise for p in pinned_points(series.points, series.variety)) < 300_000
    )  # no Sharbati (₹3,300)
    assert (await store.get_prices_today("wheat")).by_mandi["indore"].modal == 275_000


async def test_missing_pinned_variety_today_is_stale_not_substituted(backend):
    await preload(backend, history(60) + history(60, variety="Sharbati", base=3300))
    # Lokwan did not report today
    await run_ingest(backend, FakeSource([raw("Indore", "Sharbati", TODAY, 3300)]), CFG, NOW)
    p = (await Store(backend).get_prices_today("wheat")).by_mandi["indore"]
    assert p.date == TODAY - timedelta(days=1)  # Lokwan's last report, dated; not Sharbati's
    assert p.modal == 270_000


async def test_too_little_history_leaves_the_series_unpinned_and_reported(backend):
    await preload(backend, history(10))
    result = await run_ingest(backend, FakeSource([raw("Indore", "Lokwan", TODAY, 2750)]), CFG, NOW)
    assert result["status"] == "partial"
    assert "no pinned variety: wheat_indore" in result["errors"]
    assert await Store(backend).get_prices_today("wheat") is None


async def test_a_failing_commodity_does_not_stop_the_others(backend):
    class Flaky(FakeSource):
        async def rows(self, commodity, on=None):
            if commodity == "Soyabean":
                raise TimeoutError("boom")
            return await super().rows(commodity, on)

    await preload(backend, history(60))
    result = await run_ingest(backend, Flaky([raw("Indore", "Lokwan", TODAY, 2750)]), CFG, NOW)
    assert result["status"] == "partial" and "soybean: TimeoutError" in result["errors"]
    assert await Store(backend).get_prices_today("wheat") is not None


async def test_backfill_loads_history_and_lists_coverage(backend):
    rows = history(90, end=TODAY)
    result = await run_backfill(backend, FakeSource(rows), CFG, NOW, 90)
    assert result["days_per_series"]["wheat_indore"] == 90
    series = await Store(backend).get_price_series("wheat", "indore")
    assert len(series.points) == 90 and series.variety == "Lokwan"


async def test_backfill_from_csv_export(backend, tmp_path):
    f = tmp_path / "export.csv"
    lines = ["State,District,Market,Commodity,Variety,Arrival Date,Min Price,Max Price,Modal Price"]
    for i in range(60):
        d = (TODAY - timedelta(days=i)).strftime("%d/%m/%Y")
        lines.append(f"Madhya Pradesh,Indore,Indore,Wheat,Lokwan,{d},2600,2900,2750")
    f.write_text("\n".join(lines))
    result = await run_backfill(backend, FakeSource([]), CFG, NOW, 90, csv_rows=rows_from_csv(f))
    assert result["days_per_series"] == {"wheat_indore": 60}


# Snapshot mode runs the same pipeline, so it must give the same tool-visible prices.


def _snapshot_file(tmp_path, rows):
    f = tmp_path / "rows.json"
    f.write_text(json.dumps({"rows": rows}))
    return f


async def test_snapshot_source_gives_the_same_prices_as_live(backend, tmp_path):
    rows = history(60) + [raw("Indore", "Lokwan", TODAY, 2750)]
    live, snap = MemoryBackend(), MemoryBackend()
    await preload(live, history(60))
    await run_ingest(live, FakeSource([raw("Indore", "Lokwan", TODAY, 2750)]), CFG, NOW)
    await run_backfill(snap, SnapshotSource(_snapshot_file(tmp_path, rows)), CFG, NOW, 120)
    a = await Store(live).get_prices_today("wheat")
    b = await Store(snap).get_prices_today("wheat")
    assert a == b


async def test_committed_snapshot_loads_every_series(backend):
    await run_backfill(backend, SnapshotSource(), CFG, NOW, 120)
    store = Store(backend)
    for crop in ("soybean", "wheat", "chana"):
        today = await store.get_prices_today(crop)
        assert set(today.by_mandi) == {"indore", "dewas", "ujjain", "sanwer", "mhow"}


# --- HTTP ---


@pytest.fixture
def client(backend):
    app = create_app()
    app.dependency_overrides[get_backend] = lambda: backend
    app.dependency_overrides[get_now] = lambda: NOW
    app.dependency_overrides[get_push] = lambda: FakePush()
    app.dependency_overrides[get_row_source] = lambda: FakeSource(
        history(60) + [raw("Indore", "Lokwan", TODAY, 2750)]
    )
    asyncio.run(preload(backend, history(60)))
    return app, TestClient(app)


def test_job_endpoints_reject_callers_without_oidc(client):
    _, c = client
    assert c.post("/internal/jobs/mandi-ingest").status_code == 401
    assert c.post("/internal/jobs/mandi-backfill?days=30").status_code == 401


def test_job_endpoints_run_for_the_scheduler(client, backend):
    app, c = client
    app.dependency_overrides[require_scheduler] = lambda: None
    r = c.post("/internal/jobs/mandi-ingest")
    assert r.status_code == 200 and r.json()["status"] == "ok"
    r = c.post("/internal/jobs/mandi-backfill?days=30")
    assert r.status_code == 200 and r.json()["rows"] > 0


async def test_successful_ingest_pushes_prices_updated_to_each_farmer(backend):
    from sarathi.store.models import Farmer

    store = Store(backend)
    await store.put_farmer(Farmer(id="f1", name="A"))
    await store.put_farmer(Farmer(id="f2", name="B"))
    await preload(backend, history(60))
    push = FakePush()
    await run_ingest(backend, FakeSource([raw("Indore", "Lokwan", TODAY, 2750)]), CFG, NOW, push)
    assert sorted(push.data_messages, key=lambda m: m[0]) == [
        ("f1", {"type": "prices_updated"}),
        ("f2", {"type": "prices_updated"}),
    ]


async def test_failed_ingest_sends_no_push(backend):
    push = FakePush()
    await run_ingest(backend, FakeSource([]), CFG, NOW, push)
    assert push.data_messages == []
