"""Mandi ingest job (HLD §11, PRD M-1, M-6, M-7): rows -> Price series + prices_today.

Ingest is per mandi and crop, never per farmer. Re-running with the same rows writes the same
documents (idempotent). Each series is pinned to one variety; points of other varieties stay in
`points` but must be read through `domain.prices.pinned_points`, so a trend never mixes varieties.
"""

import logging
import math
from collections import defaultdict
from collections.abc import Iterable
from datetime import UTC, date, datetime, timedelta, timezone
from typing import Annotated, Any

from fastapi import APIRouter, Depends, Query

from sarathi.admin.auth import require_scheduler
from sarathi.domain.prices import pinned_points, price_today
from sarathi.integrations.agmarknet import (
    AgmarknetClient,
    MandiConfig,
    Observation,
    RowSource,
    SnapshotSource,
    load_config,
    parse_rows,
)
from sarathi.integrations.fcm import FcmPush, Push
from sarathi.settings import Settings, get_settings
from sarathi.store.backend import Backend
from sarathi.store.models import Crop, Mandi, MandiPriceToday, PricePoint, PriceSeries, PricesToday
from sarathi.store.service import Store

log = logging.getLogger(__name__)
IST = timezone(timedelta(hours=5, minutes=30))
KEEP_DAYS = 120
PIN_WINDOW_DAYS = 90
PIN_MIN_RATIO = 0.6
# One request per commodity per day: long backfills would outlive a Cloud Run request.
# Use `make mandi-backfill` (the CLI) for 90 days.
MAX_HTTP_BACKFILL_DAYS = 30


def ist_today(now: datetime) -> date:
    return now.astimezone(IST).date()


def choose_variety(points: Iterable[PricePoint], preferred: list[str], today: date) -> str | None:
    """First preferred variety reported on >= 60% of the last 90 days; None if none qualifies."""
    start = today - timedelta(days=PIN_WINDOW_DAYS)
    needed = math.ceil(PIN_MIN_RATIO * PIN_WINDOW_DAYS)
    days: dict[str, set[date]] = defaultdict(set)
    for p in points:
        if p.variety and start < p.date <= today:
            days[p.variety.lower()].add(p.date)
    return next((v for v in preferred if len(days[v.lower()]) >= needed), None)


def _merge(existing: list[PricePoint], obs: Iterable[Observation], today: date) -> list[PricePoint]:
    by_key = {(p.date, (p.variety or "").lower()): p for p in existing}
    for o in obs:
        by_key[(o.date, o.variety.lower())] = PricePoint(
            date=o.date,
            min=o.min_paise,
            modal=o.modal_paise,
            max=o.max_paise,
            variety=o.variety,
        )
    cutoff = today - timedelta(days=KEEP_DAYS)
    return sorted(
        (p for p in by_key.values() if p.date > cutoff), key=lambda p: (p.date, p.variety)
    )


async def upsert_prices(
    store: Store,
    cfg: MandiConfig,
    observations: list[Observation],
    *,
    today: date,
    now: datetime,
    source: str,
) -> dict[str, Any]:
    """Merge observations into every affected series, then rebuild prices_today per crop."""
    for m in cfg.mandis:
        await store.put_mandi(
            Mandi(
                id=m.id,
                names=m.names,
                district=m.district,
                state=cfg.state,
                agmarknet_market=m.agmarknet_market,
            )
        )
    for c in cfg.crops:
        await store.put_crop(
            Crop(id=c.id, names=c.names, agmarknet_commodity=c.agmarknet_commodity)
        )

    by_series: dict[tuple[str, str], list[Observation]] = defaultdict(list)
    for o in observations:
        by_series[(o.crop_id, o.mandi_id)].append(o)

    unpinned: list[str] = []
    stale: list[str] = []
    for crop in cfg.crops:
        by_mandi: dict[str, MandiPriceToday] = {}
        for mandi in cfg.mandis:
            existing = await store.get_price_series(crop.id, mandi.id)
            new = by_series.get((crop.id, mandi.id), [])
            if existing is None and not new:
                continue
            points = _merge(existing.points if existing else [], new, today)
            # A pin is kept once made; changing it silently would mix varieties in a trend.
            variety = (existing.variety if existing else None) or choose_variety(
                points, crop.varieties, today
            )
            series = PriceSeries(
                crop_id=crop.id,
                mandi_id=mandi.id,
                variety=variety,
                points=points,
                last_date=max((q.date for q in pinned_points(points, variety)), default=None),
                source=source,
                fetched_at=now,
            )
            await store.put_price_series(series)
            if variety is None:
                unpinned.append(f"{crop.id}_{mandi.id}")
                continue
            tp = price_today(pinned_points(series.points, series.variety), today)
            if tp is None:
                continue
            if tp.stale:
                stale.append(f"{crop.id}_{mandi.id}")
            by_mandi[mandi.id] = MandiPriceToday(
                date=tp.date,
                min=tp.min_paise,
                modal=tp.modal_paise,
                max=tp.max_paise,
                prev_modal=tp.modal_paise - tp.change_paise
                if tp.change_paise is not None
                else None,
            )
        if by_mandi:
            await store.put_prices_today(
                PricesToday(
                    crop_id=crop.id,
                    by_mandi=by_mandi,
                    as_of=max(p.date for p in by_mandi.values()),
                )
            )
    return {"unpinned": unpinned, "stale": stale}


async def record_run(
    backend: Backend, job: str, now: datetime, rows: int, errors: list[str], status: str
) -> str:
    run_id = f"{job}-{now.astimezone(UTC):%Y%m%dT%H%M%S}"
    await backend.set(
        f"ingest_runs/{run_id}",
        {"job": job, "started_at": now, "rows": rows, "errors": errors, "status": status},
    )
    return run_id


async def run_ingest(
    backend: Backend,
    source: RowSource,
    cfg: MandiConfig,
    now: datetime,
    push: Push | None = None,
) -> dict[str, Any]:
    """Fetch the latest day per crop and upsert it. A failing commodity is reported, not fatal."""
    today = ist_today(now)
    raw: list[dict[str, Any]] = []
    errors: list[str] = []
    for crop in cfg.crops:
        try:
            raw.extend(await source.rows(crop.agmarknet_commodity))
        except Exception as e:  # noqa: BLE001 - one bad commodity must not stop the others
            errors.append(f"{crop.id}: {type(e).__name__}")
    observations, rejected = parse_rows(raw, cfg)
    if rejected:
        errors.append(f"{rejected} rows rejected")
    notes = await upsert_prices(
        Store(backend), cfg, observations, today=today, now=now, source="agmarknet"
    )
    errors += [f"no pinned variety: {s}" for s in notes["unpinned"]]
    status = "ok" if observations and not errors else "partial" if observations else "failed"
    run_id = await record_run(backend, "mandi-ingest", now, len(observations), errors, status)
    if push is not None and observations:
        await _notify_prices_updated(Store(backend), push)
    return {"run_id": run_id, "status": status, "rows": len(observations), "errors": errors}


async def _notify_prices_updated(store: Store, push: Push) -> None:
    """Widget refresh (data-only). One farmer's push failing must not fail the ingest."""
    for farmer in await store.list_farmers():
        try:
            await push.data(farmer.id, {"type": "prices_updated"})
        except Exception:  # noqa: BLE001
            log.exception("prices_updated push failed", extra={"farmer": farmer.id})


# --- HTTP: Cloud Scheduler, OIDC (HLD §7, §16) ---

router = APIRouter(prefix="/internal/jobs", dependencies=[Depends(require_scheduler)])


def get_backend(settings: Annotated[Settings, Depends(get_settings)]) -> Backend:
    from google.cloud import firestore

    from sarathi.store.firestore import FirestoreBackend

    return FirestoreBackend(firestore.AsyncClient(project=settings.gcp_project))


def get_row_source(settings: Annotated[Settings, Depends(get_settings)]) -> RowSource:
    if settings.mandi_source == "snapshot":
        return SnapshotSource()
    key = settings.datagov_api_key.get_secret_value() if settings.datagov_api_key else ""
    return AgmarknetClient(api_key=key)


def get_push() -> Push:
    return FcmPush()


def get_now() -> datetime:
    return datetime.now(UTC)


@router.post("/mandi-ingest")
async def mandi_ingest(
    backend: Annotated[Backend, Depends(get_backend)],
    source: Annotated[RowSource, Depends(get_row_source)],
    now: Annotated[datetime, Depends(get_now)],
    push: Annotated[Push, Depends(get_push)],
) -> dict[str, Any]:
    return await run_ingest(backend, source, load_config(), now, push)


@router.post("/mandi-backfill")
async def mandi_backfill(
    backend: Annotated[Backend, Depends(get_backend)],
    source: Annotated[RowSource, Depends(get_row_source)],
    now: Annotated[datetime, Depends(get_now)],
    days: Annotated[int, Query(ge=1, le=MAX_HTTP_BACKFILL_DAYS)] = 30,
) -> dict[str, Any]:
    from sarathi.jobs.backfill import run_backfill

    return await run_backfill(backend, source, load_config(), now, days)
