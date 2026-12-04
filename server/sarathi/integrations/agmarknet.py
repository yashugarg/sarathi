"""data.gov.in Agmarknet client, name mapping and row validation (HLD §11, PRD M-1).

Row sources return raw API-shaped dicts (`market`, `commodity`, `variety`, `arrival_date`
dd/mm/yyyy, `min_price`/`max_price`/`modal_price` in Rs per quintal). `parse_rows` maps names to
our ids and drops invalid rows; the snapshot source serves the same shape from `seed/`.
"""

import asyncio
import json
from collections.abc import Iterable
from dataclasses import dataclass
from datetime import date, datetime
from pathlib import Path
from typing import Any, Protocol

import requests
import yaml
from pydantic import BaseModel, ConfigDict

CONTENT = Path(__file__).resolve().parents[1] / "content" / "mandis_mp.yaml"
# Repo checkout: <repo>/seed. Cloud Run image: /app/seed.
_SNAPSHOT_DIRS = [
    Path(__file__).resolve().parents[3] / "seed" / "mandi_snapshot",
    Path("/app/seed/mandi_snapshot"),
]
SNAPSHOT_FILE = "rows.json"

# "Variety-wise Daily Market Prices Data of Commodity" on data.gov.in. ⚠ verify the resource id
# with the real key (ticket 11); it is the one thing that can't be checked offline.
RESOURCE_URL = "https://api.data.gov.in/resource/35985678-0d79-46b4-9ed6-6f13308a1d24"
PAGE_SIZE = 500


class CropCfg(BaseModel):
    id: str
    names: dict[str, str]
    agmarknet_commodity: str
    varieties: list[str]


class MandiCfg(BaseModel):
    id: str
    names: dict[str, str]
    district: str
    agmarknet_market: str


class MandiConfig(BaseModel):
    state: str
    mandis: list[MandiCfg]
    crops: list[CropCfg]


def load_config(path: Path = CONTENT) -> MandiConfig:
    return MandiConfig.model_validate(yaml.safe_load(path.read_text(encoding="utf-8")))


class Observation(BaseModel):
    model_config = ConfigDict(frozen=True)

    crop_id: str
    mandi_id: str
    date: date
    variety: str
    min_paise: int
    modal_paise: int
    max_paise: int


def _rupees_to_paise(v: Any) -> int | None:
    try:
        return round(float(v) * 100)
    except (TypeError, ValueError):
        return None


def _normalize_keys(row: dict[str, Any]) -> dict[str, Any]:
    """`Arrival_Date`, `Modal_x0020_Price`, `modal price` -> `arrival_date`, `modal_price`."""
    return {
        str(k).strip().lower().replace("_x0020_", "_").replace(" ", "_"): v for k, v in row.items()
    }


def parse_rows(rows: Iterable[dict[str, Any]], cfg: MandiConfig) -> tuple[list[Observation], int]:
    """Map and validate raw rows. Returns (observations, rejected count).

    Rows for markets or commodities we don't track are ignored, not rejected. A repeated
    (crop, mandi, date, variety) keeps the last row.
    """
    mandi_by_market = {m.agmarknet_market.lower(): m.id for m in cfg.mandis}
    crop_by_commodity = {c.agmarknet_commodity.lower(): c.id for c in cfg.crops}
    varieties = {c.id: {v.lower(): v for v in c.varieties} for c in cfg.crops}
    out: dict[tuple[str, str, date, str], Observation] = {}
    rejected = 0
    for raw in rows:
        r = _normalize_keys(raw)
        mandi = mandi_by_market.get(str(r.get("market", "")).strip().lower())
        crop = crop_by_commodity.get(str(r.get("commodity", "")).strip().lower())
        if mandi is None or crop is None:
            continue
        try:
            day = datetime.strptime(str(r.get("arrival_date", "")).strip(), "%d/%m/%Y").date()
        except ValueError:
            rejected += 1
            continue
        lo = _rupees_to_paise(r.get("min_price"))
        hi = _rupees_to_paise(r.get("max_price"))
        mid = _rupees_to_paise(r.get("modal_price"))
        variety = str(r.get("variety", "")).strip()
        # Config spelling, so "LOKWAN" and "Lokwan" are one variety everywhere downstream.
        variety = varieties[crop].get(variety.lower(), variety)
        if lo is None or hi is None or mid is None or not variety:
            rejected += 1
            continue
        # Same rule as domain PricePoint: Agmarknet sometimes reports min 0.
        if not (0 <= lo <= mid <= hi and mid > 0):
            rejected += 1
            continue
        out[(crop, mandi, day, variety)] = Observation(
            crop_id=crop,
            mandi_id=mandi,
            date=day,
            variety=variety,
            min_paise=lo,
            modal_paise=mid,
            max_paise=hi,
        )
    return list(out.values()), rejected


class RowSource(Protocol):
    """`on=None` means the latest day the source has."""

    async def rows(self, commodity: str, on: date | None = None) -> list[dict[str, Any]]: ...


@dataclass
class AgmarknetClient:
    api_key: str
    state: str = "Madhya Pradesh"
    timeout: float = 30

    def _get_page(self, commodity: str, on: date | None, offset: int) -> dict[str, Any]:
        params: dict[str, Any] = {
            "api-key": self.api_key,
            "format": "json",
            "limit": PAGE_SIZE,
            "offset": offset,
            "filters[state.keyword]": self.state,
            "filters[commodity]": commodity,
        }
        if on is not None:
            params["filters[arrival_date]"] = on.strftime("%d/%m/%Y")
        resp = requests.get(RESOURCE_URL, params=params, timeout=self.timeout)
        # Don't log or re-raise with `resp.url`: it carries the key.
        if resp.status_code >= 400:
            raise RuntimeError(f"data.gov.in returned HTTP {resp.status_code}")
        return resp.json()

    async def rows(self, commodity: str, on: date | None = None) -> list[dict[str, Any]]:
        out: list[dict[str, Any]] = []
        offset = 0
        while True:
            page = await asyncio.to_thread(self._get_page, commodity, on, offset)
            records = page.get("records", [])
            out.extend(records)
            if len(records) < PAGE_SIZE:
                return out
            offset += PAGE_SIZE


class SnapshotSource:
    """Serves the frozen `seed/mandi_snapshot/rows.json`, a data.gov.in outage can't hurt (§19)."""

    def __init__(self, path: Path | None = None) -> None:
        if path is None:
            path = next(
                (d / SNAPSHOT_FILE for d in _SNAPSHOT_DIRS if (d / SNAPSHOT_FILE).exists()),
                _SNAPSHOT_DIRS[0] / SNAPSHOT_FILE,
            )
        self._rows: list[dict[str, Any]] = json.loads(path.read_text(encoding="utf-8"))["rows"]

    async def rows(self, commodity: str, on: date | None = None) -> list[dict[str, Any]]:
        mine = [r for r in self._rows if r["commodity"].lower() == commodity.lower()]
        if on is not None:
            return [r for r in mine if r["arrival_date"] == on.strftime("%d/%m/%Y")]
        days = {datetime.strptime(r["arrival_date"], "%d/%m/%Y").date() for r in mine}
        if not days:
            return []
        latest = max(days).strftime("%d/%m/%Y")
        return [r for r in mine if r["arrival_date"] == latest]
