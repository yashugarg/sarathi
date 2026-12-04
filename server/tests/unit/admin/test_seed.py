"""The demo seed's projections are pinned to hand-worked literals (PRD §8, HLD §19).

Working, in paise: Ramu 22 days x 30,000 = 660,000 earned, 200,000 + 220,000 paid -> 240,000 owed
(PRD journey 1: "Ramu ka ₹2,400 baaki"). Shyam yearly 6,000,000, 1,000,000 paid. Geeta 1,500 kg x
300 = 450,000, 300,000 paid. Gupta credit 2,200,000 + 1,200,000, 2,000,000 repaid. Sale 46 qtl x
465,000 = 21,390,000; costs 14,090,000; profit 7,300,000 (PRD journey 6: "₹73,000 ka fayda").
"""

from datetime import UTC, datetime

import pytest

from sarathi.admin.seed import build_farmer_docs, load_farmer, load_seed
from sarathi.domain.ledger import EntryKind
from sarathi.store.memory import MemoryBackend
from sarathi.store.models import Draft
from sarathi.store.service import Store


@pytest.fixture(scope="module")
def docs():
    return build_farmer_docs(load_seed(), "demo_ramesh")


def _party(docs, pid):
    return docs[f"farmers/demo_ramesh/parties/{pid}"]


def test_party_balances_match_the_prd_script(docs):
    got = {
        pid: (p["earned_paise"], p["paid_paise"], p["balance_paise"])
        for pid in ("ramu", "shyam", "geeta", "gupta")
        for p in [_party(docs, pid)]
    }
    assert got == {
        "ramu": (660_000, 420_000, 240_000),
        "shyam": (6_000_000, 1_000_000, 5_000_000),
        "geeta": (450_000, 300_000, 150_000),
        "gupta": (3_400_000, 2_000_000, 1_400_000),
    }


def test_season_summary_matches_the_prd_script(docs):
    s = docs["farmers/demo_ramesh/summaries/kharif_2026"]
    assert s["sales_paise"] == 21_390_000
    assert s["costs_paise"] == 14_090_000
    assert s["profit_paise"] == 7_300_000
    assert s["costs_by_category"] == {
        "labour": 7_110_000,
        "seed": 2_400_000,
        "fertiliser": 2_200_000,
        "spray": 1_200_000,
        "diesel": 800_000,
        "other": 380_000,
    }
    assert s["dues_to_pay_paise"] == 6_790_000
    assert s["dues_to_receive_paise"] == 0
    assert s["by_month"]["2026-11"]["sales_paise"] == 21_390_000


def test_farmer_plots_and_entries(docs):
    f = docs["farmers/demo_ramesh"]
    assert (f["name"], f["current_season_id"]) == ("रमेश", "kharif_2026")
    assert docs["farmers/demo_ramesh/plots/plot_2"]["tenure"] == "leased"
    entries = [d for p, d in docs.items() if "/entries/" in p]
    assert len(entries) == 38
    sale = docs["farmers/demo_ramesh/entries/e_sale_soy"]
    assert (sale["kind"], sale["date"], sale["month"], sale["source"]) == (
        "sale",
        "2026-11-26",
        "2026-11",
        "seed",
    )
    assert sale["season_id"] == "kharif_2026"


def test_every_document_carries_its_id(docs):
    for path in (
        "farmers/demo_ramesh",
        "farmers/demo_ramesh/parties/ramu",
        "farmers/demo_ramesh/entries/e_sale_soy",
        "farmers/demo_ramesh/plots/plot_1",
    ):
        assert docs[path]["id"] == path.rsplit("/", 1)[1]


def test_one_open_follow_up(docs):
    follow_ups = [d["follow_up"] for p, d in docs.items() if "/diagnoses/" in p]
    assert [f["status"] for f in follow_ups] == ["open"]


def test_every_path_lives_under_the_requested_farmer():
    other = build_farmer_docs(load_seed(), "judge_1")
    assert all(p.startswith("farmers/judge_1") for p in other)
    assert other["farmers/judge_1/parties/ramu"]["balance_paise"] == 240_000


async def test_store_reads_the_seeded_farmer_and_confirms_a_draft():
    backend = MemoryBackend()
    await load_farmer(backend, "demo_ramesh")
    store = Store(backend)
    sid = "kharif_2026"

    assert {p.id for p in await store.list_parties("demo_ramesh")} == {
        "ramu",
        "shyam",
        "geeta",
        "gupta",
        "agrawal",
    }
    assert len(await store.list_entries("demo_ramesh", sid)) == 38
    assert (await store.get_balance("demo_ramesh", "ramu")).balance_paise == 240_000

    now = datetime(2026, 12, 5, 9, 0, tzinfo=UTC)
    draft = Draft(
        id="d1",
        farmer_id="demo_ramesh",
        kind=EntryKind.LABOUR_ADVANCE,
        fields={"party_id": "ramu", "amount_paise": 50_000, "date": "2026-12-05"},
    )
    await store.put_draft(draft, now)
    await store.confirm_draft("demo_ramesh", "d1", now)

    assert (await store.get_balance("demo_ramesh", "ramu")).balance_paise == 190_000
    assert (await store.get_summary("demo_ramesh", sid)).profit_paise == 7_300_000
    diag = await store.get_diagnosis("demo_ramesh", "diag_plot2_yellow")
    assert (diag.plot_id, diag.crop) == ("plot_2", "soybean")
