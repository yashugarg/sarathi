"""Demo farmer seed: YAML -> Firestore documents (HLD §9.1, §19).

Balances and the Season summary are computed with `domain.ledger.project`, never typed into the
YAML (invariant 1). Documents follow HLD §9.1 directly; this module writes through a thin sink
rather than the store/ repositories (ticket 07a, built in parallel). Once 07a merges, swap the
sink for its repositories if the document shapes still agree.
"""

from collections.abc import Awaitable, Callable
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import yaml

from sarathi.domain.ledger import Entry, Party, project
from sarathi.store.backend import Backend

IST = timezone(timedelta(hours=5, minutes=30))
# Repo checkout: <repo>/seed. Cloud Run image: /app/seed (the image must copy it in, see ticket 24).
_SEED_DIRS = [Path(__file__).resolve().parents[3] / "seed", Path("/app/seed")]


def load_seed(path: Path | None = None) -> dict[str, Any]:
    if path is None:
        path = next(
            (d / "demo_farmer.yaml" for d in _SEED_DIRS if (d / "demo_farmer.yaml").exists()),
            _SEED_DIRS[0] / "demo_farmer.yaml",
        )
    return yaml.safe_load(path.read_text(encoding="utf-8"))


def _noon_ist(d: date) -> datetime:
    return datetime(d.year, d.month, d.day, 12, tzinfo=IST)


def _plain(value: Any) -> Any:
    """Dates to ISO strings (Firestore has no date type) and Decimals to numbers, recursively."""
    if isinstance(value, dict):
        return {k: _plain(v) for k, v in value.items()}
    if isinstance(value, list):
        return [_plain(v) for v in value]
    if isinstance(value, datetime):
        return value
    if isinstance(value, date):
        return value.isoformat()
    return value


def build_farmer_docs(seed: dict[str, Any], farmer_id: str) -> dict[str, dict[str, Any]]:
    """Every document of one farmer's tree, keyed by path. Pure: same seed, same output."""
    root = f"farmers/{farmer_id}"
    farmer = seed["farmer"]
    season_id = farmer["current_season_id"]
    docs: dict[str, dict[str, Any]] = {}

    created = _noon_ist(min(e["date"] for e in seed["entries"]))
    docs[root] = {
        **{k: _plain(v) for k, v in farmer.items()},
        "id": farmer_id,
        "created_at": created,
    }

    for plot in seed["plots"]:
        docs[f"{root}/plots/{plot['id']}"] = _plain(plot)

    entries = [
        Entry(**{**e, "season_id": season_id, "amount_paise": e.get("amount_paise", 0)})
        for e in seed["entries"]
    ]
    for raw in seed["entries"]:
        d: date = raw["date"]
        docs[f"{root}/entries/{raw['id']}"] = {
            **_plain(raw),
            "amount_paise": raw.get("amount_paise", 0),
            "credit": raw.get("credit", False),
            "season_id": season_id,
            "month": d.strftime("%Y-%m"),
            "status": "active",
            "source": raw.get("source", "seed"),
            "draft_id": f"seed-{raw['id']}",
            "created_at": _noon_ist(d),
        }

    parties = [
        Party(id=p["id"], name=p["name"], kind=p["kind"], terms=p.get("terms"))
        for p in seed["parties"]
    ]
    result = project(entries, parties)
    for p in seed["parties"]:
        bal = result.parties[p["id"]]
        dates = [e["date"] for e in seed["entries"] if e.get("party_id") == p["id"]]
        docs[f"{root}/parties/{p['id']}"] = {
            **_plain(p),
            **bal.model_dump(),
            "last_entry_at": _noon_ist(max(dates)) if dates else None,
        }

    docs[f"{root}/summaries/{season_id}"] = {
        **result.summary.model_dump(),
        "updated_at": created,
    }

    for diag in seed.get("diagnoses", []):
        docs[f"{root}/diagnoses/{diag['id']}"] = _plain(
            {k: v for k, v in diag.items() if k != "id"}
        )

    return docs


async def load_farmer(
    backend: Backend,
    farmer_id: str,
    seed: dict[str, Any] | None = None,
    *,
    wipe: Callable[[str], Awaitable[None]] | None = None,
) -> int:
    """Reload one farmer's tree from the seed through the store Backend; returns the doc count.

    `wipe(root_path)` clears the existing tree first (reset); omit it for a fresh farmer.
    """
    docs = build_farmer_docs(seed or load_seed(), farmer_id)
    root = f"farmers/{farmer_id}"
    if wipe:
        await wipe(root)
    for path, data in docs.items():
        await backend.set(path, data)
    return len(docs)


def firestore_wipe(client: Any) -> Callable[[str], Awaitable[None]]:
    async def wipe(root_path: str) -> None:
        await client.recursive_delete(client.document(root_path))

    return wipe
