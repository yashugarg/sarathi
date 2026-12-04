"""The assembled prompt for the demo farmer is pinned (regenerate: PIN_PROMPT=1 pytest)."""

import os
from pathlib import Path

from sarathi.coordinator.coordinator import Coordinator
from sarathi.domain.ledger import Party, PartyKind
from sarathi.domain.workers import WorkerTerms
from sarathi.store.memory import memory_store
from sarathi.store.models import Farmer, Mandi, Plot
from tests.unit.coordinator.support import HISAAB, Clock

GOLDEN = Path(__file__).parent / "golden" / "demo_prompt.hi.md"


async def demo_store():
    store = memory_store()
    await store.put_farmer(
        Farmer(
            id="demo_ramesh", name="रमेश", village="बदनावर", district="धार", state="मध्य प्रदेश",
            main_crop="soybean", mandi_ids=["dhar"], current_season_id="kharif-2026",
        )
    )  # fmt: skip
    await store.put_mandi(
        Mandi(
            id="dhar",
            names={"hi": "धार", "en": "Dhar"},
            district="धार",
            state="MP",
            agmarknet_market="Dhar",
        )
    )
    await store.put_plot(
        "demo_ramesh",
        Plot(id="p1", name="बड़ा खेत", area_acres=4.0, crop_by_season={"kharif-2026": "soybean"}),
    )
    terms = WorkerTerms(kind="daily", rate_paise=30000, start_date="2026-06-01")
    await store.put_party(
        "demo_ramesh", Party(id="ramu", name="रामू", kind=PartyKind.LABOURER, terms=terms)
    )
    return store


async def test_prompt_for_the_demo_farmer_includes_the_context_snapshot_and_matches_the_pin():
    coord = Coordinator(await demo_store(), [HISAAB], now=Clock())

    session = await coord.open_session(
        farmer_id="demo_ramesh", session_id="s", locale="hi", mode="talk"
    )

    prompt = session.system_instruction
    assert 'Address the farmer as "रमेश ji"' in prompt
    assert "बदनावर" in prompt and "रामू" in prompt and "धार" in prompt
    if os.environ.get("PIN_PROMPT"):
        GOLDEN.parent.mkdir(exist_ok=True)
        GOLDEN.write_text(prompt, encoding="utf-8")
    assert prompt == GOLDEN.read_text(encoding="utf-8")
