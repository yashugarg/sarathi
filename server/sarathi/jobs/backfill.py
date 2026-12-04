"""Mandi backfill (HLD §11, PRD M-8): load up to N days of history into the Price series.

History comes from one of two sources, the same raw-row shape either way:
- the data.gov.in API, one request per commodity per day (`run_backfill`); or
- an Agmarknet CSV export (`rows_from_csv`), if the API holds only the current day.
"""

import csv
from datetime import date, datetime, timedelta
from pathlib import Path
from typing import Any

from sarathi.integrations.agmarknet import MandiConfig, RowSource, parse_rows
from sarathi.jobs.mandi_ingest import ist_today, record_run, upsert_prices
from sarathi.store.backend import Backend
from sarathi.store.service import Store


def rows_from_csv(path: Path) -> list[dict[str, Any]]:
    """Agmarknet export -> API-shaped rows. Header names are matched case-insensitively."""
    with path.open(encoding="utf-8-sig", newline="") as f:
        return [
            {(k or "").strip().lower().replace(" ", "_"): v for k, v in row.items()}
            for row in csv.DictReader(f)
        ]


async def run_backfill(
    backend: Backend,
    source: RowSource,
    cfg: MandiConfig,
    now: datetime,
    days: int,
    *,
    csv_rows: list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    today = ist_today(now)
    raw: list[dict[str, Any]] = list(csv_rows or [])
    errors: list[str] = []
    if csv_rows is None:
        for crop in cfg.crops:
            failed = 0
            for offset in range(days):
                day: date = today - timedelta(days=offset)
                try:
                    raw.extend(await source.rows(crop.agmarknet_commodity, day))
                except Exception:  # noqa: BLE001 - a missing day is a gap, listed below
                    failed += 1
            if failed:
                errors.append(f"{crop.id}: {failed} days failed to fetch")
    observations, rejected = parse_rows(raw, cfg)
    start = today - timedelta(days=days)
    observations = [o for o in observations if start < o.date <= today]
    if rejected:
        errors.append(f"{rejected} rows rejected")
    notes = await upsert_prices(
        Store(backend), cfg, observations, today=today, now=now, source="agmarknet"
    )
    errors += [f"no pinned variety: {s}" for s in notes["unpinned"]]
    # M-8: list the gaps so a human can judge coverage (>= 60 of 90 days per series).
    covered: dict[str, set[date]] = {}
    for o in observations:
        covered.setdefault(f"{o.crop_id}_{o.mandi_id}", set()).add(o.date)
    coverage = {k: len(v) for k, v in sorted(covered.items())}
    status = "ok" if observations and not errors else "partial" if observations else "failed"
    run_id = await record_run(backend, "mandi-backfill", now, len(observations), errors, status)
    return {
        "run_id": run_id,
        "status": status,
        "rows": len(observations),
        "days_per_series": coverage,
        "errors": errors,
    }
