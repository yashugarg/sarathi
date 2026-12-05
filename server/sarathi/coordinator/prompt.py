"""System instruction = persona + farmer context snapshot + Agent sections (HLD §7.2, §7.3)."""

from datetime import datetime
from pathlib import Path
from typing import Any

import yaml

from sarathi.coordinator.registry import Agent
from sarathi.store.models import DraftStatus
from sarathi.store.service import Store

_HERE = Path(__file__).resolve().parent


async def snapshot(store: Store, farmer_id: str, locale: str, now: datetime) -> dict[str, Any]:
    """A hint for names and defaults, never the source of truth (HLD §7.2)."""
    farmer = await store.get_farmer(farmer_id)
    if farmer is None:
        return {"today": now.date().isoformat()}
    mandis = [await store.get_mandi(m) for m in farmer.mandi_ids]
    parties = await store.list_parties(farmer_id)
    drafts = await store.open_drafts(farmer_id, now)
    feed = await store.list_feed(farmer_id, limit=5)
    return {
        "today": now.date().isoformat(),
        "season": farmer.current_season_id,
        "farmer": {
            "name": farmer.name,
            "village": farmer.village,
            "district": farmer.district,
            "main_crop": farmer.main_crop,
        },
        "plots": [
            {"name": p.name, "acres": p.area_acres, "crops": p.crop_by_season}
            for p in await store.list_plots(farmer_id)
        ],
        "mandis": [m.names.get(locale, m.names.get("hi", m.id)) for m in mandis if m],
        "parties": [
            {
                "id": p.id,
                "name": p.name,
                "kind": p.kind.value,
                "terms": p.terms.model_dump(mode="json", exclude_none=True) if p.terms else None,
            }
            for p in parties
        ],
        "open_drafts": [
            {"id": d.id, "kind": d.kind.value, "card_version": d.card_version, **d.fields}
            for d in drafts
            if d.status == DraftStatus.OPEN
        ],
        "recent": [{"kind": f.kind, **f.params} for f in feed],
    }


def build_system_instruction(
    locale: str, context: dict[str, Any], agents: list[Agent], mode: str = "talk"
) -> str:
    persona_file = _HERE / f"persona.{locale}.md"
    if not persona_file.exists():
        persona_file = _HERE / "persona.hi.md"
    name = (context.get("farmer") or {}).get("name", "")
    persona = persona_file.read_text(encoding="utf-8").strip().replace("{name}", name)
    ctx = yaml.safe_dump(context, allow_unicode=True, sort_keys=False).strip()
    sections = [persona, f"# Farmer context\n```yaml\n{ctx}\n```"]
    sections += [s for s in (a.prompt(locale, mode) for a in agents) if s]
    return "\n\n".join(sections) + "\n"
