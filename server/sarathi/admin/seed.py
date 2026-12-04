"""Demo farmer seed: YAML -> Firestore documents (HLD §9.1, §19).

Balances and the Season summary are computed with `domain.ledger.project`, never typed into the
YAML (invariant 1). Documents follow HLD §9.1 directly; this module writes through a thin sink
rather than the store/ repositories (ticket 07a, built in parallel). Once 07a merges, swap the
sink for its repositories if the document shapes still agree.
"""

from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Protocol

import yaml

from sarathi.domain.ledger import Entry, Party, project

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
        **{k: _plain(v) for k, v in farmer.items() if k != "id"},
        "created_at": created,
    }

    for plot in seed["plots"]:
        docs[f"{root}/plots/{plot['id']}"] = _plain({k: v for k, v in plot.items() if k != "id"})

    entries = [
        Entry(**{**e, "season_id": season_id, "amount_paise": e.get("amount_paise", 0)})
        for e in seed["entries"]
    ]
    for raw in seed["entries"]:
        d: date = raw["date"]
        docs[f"{root}/entries/{raw['id']}"] = {
            **_plain({k: v for k, v in raw.items() if k != "id"}),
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
            **_plain({k: v for k, v in p.items() if k != "id"}),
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


class TreeSink(Protocol):
    async def replace_tree(self, root_path: str, docs: dict[str, dict[str, Any]]) -> None:
        """Delete everything under `root_path`, then write `docs`."""


class FirestoreTree:
    def __init__(self, client: Any):
        self._db = client

    async def replace_tree(self, root_path: str, docs: dict[str, dict[str, Any]]) -> None:
        await self._db.recursive_delete(self._db.document(root_path))
        batch = self._db.batch()
        for i, (path, data) in enumerate(docs.items(), start=1):
            batch.set(self._db.document(path), data)
            if i % 400 == 0:  # batches cap at 500 writes
                await batch.commit()
                batch = self._db.batch()
        await batch.commit()


async def load_farmer(sink: TreeSink, farmer_id: str, seed: dict[str, Any] | None = None) -> int:
    """Wipe and reload one farmer's tree from the seed; returns the document count."""
    docs = build_farmer_docs(seed or load_seed(), farmer_id)
    await sink.replace_tree(f"farmers/{farmer_id}", docs)
    return len(docs)
