"""Run the mandi jobs from a shell (needs GCP credentials; DATAGOV_API_KEY in .env.local).

    uv run python -m sarathi.jobs.mandi_cli backfill [--days 90] [--csv export.csv]
    uv run python -m sarathi.jobs.mandi_cli ingest
    uv run python -m sarathi.jobs.mandi_cli load-snapshot      # demo fallback: seed -> Firestore
    uv run python -m sarathi.jobs.mandi_cli refresh-snapshot   # Firestore -> seed/mandi_snapshot

Firestore target: the emulator when FIRESTORE_EMULATOR_HOST is set, else GCP_PROJECT.
"""

import argparse
import asyncio
import json
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from sarathi.integrations.agmarknet import (
    SNAPSHOT_FILE,
    AgmarknetClient,
    MandiConfig,
    SnapshotSource,
    load_config,
)
from sarathi.jobs.backfill import rows_from_csv, run_backfill
from sarathi.jobs.mandi_ingest import run_ingest
from sarathi.settings import get_settings
from sarathi.store.backend import Backend
from sarathi.store.service import Store

SNAPSHOT_DIR = Path(__file__).resolve().parents[3] / "seed" / "mandi_snapshot"


def _backend() -> Backend:
    from google.cloud import firestore

    from sarathi.store.firestore import FirestoreBackend

    return FirestoreBackend(firestore.AsyncClient(project=get_settings().gcp_project))


def _live() -> AgmarknetClient:
    key = get_settings().datagov_api_key
    if key is None:
        raise SystemExit("DATAGOV_API_KEY is not set (put it in server/.env.local)")
    return AgmarknetClient(api_key=key.get_secret_value())


async def snapshot_rows(store: Store, cfg: MandiConfig) -> list[dict[str, Any]]:
    """Every stored point (all varieties) as API-shaped rows, oldest first."""
    rows: list[dict[str, Any]] = []
    for crop in cfg.crops:
        for mandi in cfg.mandis:
            series = await store.get_price_series(crop.id, mandi.id)
            for p in series.points if series else []:
                rows.append(
                    {
                        "state": cfg.state,
                        "district": mandi.district,
                        "market": mandi.agmarknet_market,
                        "commodity": crop.agmarknet_commodity,
                        "variety": p.variety,
                        "arrival_date": p.date.strftime("%d/%m/%Y"),
                        "min_price": str(p.min / 100),
                        "max_price": str(p.max / 100),
                        "modal_price": str(p.modal / 100),
                    }
                )
    return sorted(rows, key=lambda r: datetime.strptime(r["arrival_date"], "%d/%m/%Y"))


async def main(argv: list[str] | None = None) -> None:
    ap = argparse.ArgumentParser(prog="mandi_cli")
    sub = ap.add_subparsers(dest="cmd", required=True)
    bf = sub.add_parser("backfill")
    bf.add_argument("--days", type=int, default=90)
    bf.add_argument("--csv", type=Path)
    sub.add_parser("ingest")
    sub.add_parser("load-snapshot")
    sub.add_parser("refresh-snapshot")
    args = ap.parse_args(argv)

    cfg, backend, now = load_config(), _backend(), datetime.now(UTC)
    if args.cmd == "backfill":
        csv_rows = rows_from_csv(args.csv) if args.csv else None
        source = SnapshotSource() if csv_rows else _live()
        result = await run_backfill(backend, source, cfg, now, args.days, csv_rows=csv_rows)
    elif args.cmd == "ingest":
        result = await run_ingest(backend, _live(), cfg, now)
    elif args.cmd == "load-snapshot":
        result = await run_backfill(backend, SnapshotSource(), cfg, now, 120)
    else:
        rows = await snapshot_rows(Store(backend), cfg)
        SNAPSHOT_DIR.mkdir(parents=True, exist_ok=True)
        (SNAPSHOT_DIR / SNAPSHOT_FILE).write_text(
            json.dumps(
                {"source": "agmarknet", "frozen_at": now.isoformat(), "rows": rows}, indent=0
            )
            + "\n",
            encoding="utf-8",
        )
        result = {"rows": len(rows)}
    print(json.dumps(result, indent=2, default=str))


if __name__ == "__main__":
    asyncio.run(main())
