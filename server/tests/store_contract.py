"""Repository contract: run against the in-memory store (unit) and Firestore (emulator)."""

import uuid
from datetime import UTC, date, datetime, timedelta

import pytest

from sarathi.domain.ledger import EntryKind, EntryStatus, Party, PartyKind
from sarathi.domain.workers import TermsKind, WorkerTerms
from sarathi.store.errors import DraftIncomplete, DraftNotOpen, DraftVersionMismatch
from sarathi.store.models import Draft, DraftStatus, Farmer
from sarathi.store.service import Store

NOW = datetime(2026, 11, 20, 9, 0, tzinfo=UTC)
D = date(2026, 11, 10)


@pytest.fixture
def fid() -> str:
    return f"f-{uuid.uuid4().hex[:8]}"


async def seed(store: Store, fid: str) -> None:
    await store.put_farmer(Farmer(id=fid, name="Suresh", current_season_id="rabi-2026"))
    ramu = Party(
        id="ramu",
        name="Ramu",
        kind=PartyKind.LABOURER,
        terms=WorkerTerms(kind=TermsKind.DAILY, rate_paise=30000, start_date=date(2026, 11, 1)),
    )
    await store.put_party(fid, ramu)


def draft(fid, did, kind, **fields) -> Draft:
    return Draft(id=did, farmer_id=fid, kind=kind, fields={"date": D.isoformat(), **fields})


async def save(store, fid, did, kind, now=NOW, **fields):
    await store.put_draft(draft(fid, did, kind, **fields), now)
    return await store.confirm_draft(fid, did, now)


async def test_confirming_same_draft_twice_yields_one_entry(store, fid):
    await seed(store, fid)
    await store.put_draft(
        draft(fid, "d1", EntryKind.LABOUR_ADVANCE, party_id="ramu", amount_paise=50000), NOW
    )
    first = await store.confirm_draft(fid, "d1", NOW, source="voice", utterance_text="500 diye")
    second = await store.confirm_draft(fid, "d1", NOW)
    assert first.id == second.id
    assert len(await store.list_entries(fid)) == 1
    assert (await store.get_balance(fid, "ramu")).paid_paise == 50000  # not 1,00,000
    assert len(await store.list_feed(fid)) == 1


async def test_confirm_writes_entry_party_summary_feed(store, fid):
    await seed(store, fid)
    for i in range(8):
        await save(store, fid, f"w{i}", EntryKind.WORK_DAY, party_id="ramu", attendance="present")
    await save(store, fid, "a1", EntryKind.LABOUR_ADVANCE, party_id="ramu", amount_paise=50000)
    await save(
        store,
        fid,
        "s1",
        EntryKind.SALE,
        crop="soyabean",
        qty="10",
        unit="qtl",
        amount_paise=4500000,
    )
    bal = await store.get_balance(fid, "ramu")
    assert (bal.earned_paise, bal.paid_paise, bal.balance_paise) == (240000, 50000, 190000)
    summary = await store.get_summary(fid, "rabi-2026")  # farmer's current season
    assert summary.sales_paise == 4500000
    assert summary.costs_paise == 240000
    assert summary.profit_paise == 4260000
    entries = await store.list_entries(fid, "rabi-2026")
    assert len(entries) == 10 and entries[0].season_id == "rabi-2026"
    assert len(await store.list_feed(fid, limit=3)) == 3


async def test_void_recomputes_balance_and_summary(store, fid):
    await seed(store, fid)
    await save(store, fid, "w1", EntryKind.WORK_DAY, party_id="ramu", attendance="present")
    adv = await save(
        store, fid, "a1", EntryKind.LABOUR_ADVANCE, party_id="ramu", amount_paise=50000
    )
    sale = await save(
        store, fid, "s1", EntryKind.SALE, crop="gram", qty="1", unit="qtl", amount_paise=100000
    )
    voided = await store.void_entry(fid, adv.id, NOW, reason="galat")
    assert voided.status == EntryStatus.VOIDED
    bal = await store.get_balance(fid, "ramu")
    assert (bal.paid_paise, bal.balance_paise) == (0, 30000)
    await store.void_entry(fid, sale.id, NOW)
    kinds = {(f.kind, f.card_type) for f in await store.list_feed(fid)}
    assert ("entry_voided", "entry_voided") in kinds
    assert ("entry_saved", "entry_saved") in kinds
    summary = await store.get_summary(fid, "rabi-2026")
    assert (summary.sales_paise, summary.costs_paise) == (0, 30000)


async def test_confirm_rejects_cancelled_expired_and_incomplete(store, fid):
    await seed(store, fid)
    cancelled = draft(fid, "c1", EntryKind.OTHER_EXPENSE, amount_paise=100)
    cancelled.status = DraftStatus.CANCELLED
    await store.put_draft(cancelled, NOW)
    with pytest.raises(DraftNotOpen):
        await store.confirm_draft(fid, "c1", NOW)
    await store.put_draft(draft(fid, "e1", EntryKind.OTHER_EXPENSE, amount_paise=100), NOW)
    with pytest.raises(DraftNotOpen):
        await store.confirm_draft(fid, "e1", NOW + timedelta(minutes=16))
    incomplete = draft(fid, "m1", EntryKind.OTHER_EXPENSE)
    incomplete.missing = ["amount_paise"]
    await store.put_draft(incomplete, NOW)
    with pytest.raises(DraftIncomplete):
        await store.confirm_draft(fid, "m1", NOW)
    assert await store.list_entries(fid) == []


async def test_open_drafts_survive_until_ttl(store, fid):
    await seed(store, fid)
    d = draft(fid, "d1", EntryKind.OTHER_EXPENSE, amount_paise=100)
    d.presented_at, d.card_version = NOW, 2
    await store.put_draft(d, NOW)
    later = NOW + timedelta(minutes=14)
    listed = await store.open_drafts(fid, later)  # a fresh "connection" sees it
    assert [(x.id, x.card_version, x.presented_at) for x in listed] == [("d1", 2, NOW)]
    assert listed[0].expires_at == NOW + timedelta(minutes=15)
    assert await store.open_drafts(fid, NOW + timedelta(minutes=16)) == []
    await store.put_draft(listed[0], later)  # a change restarts the TTL
    assert len(await store.open_drafts(fid, NOW + timedelta(minutes=20))) == 1


async def test_open_drafts_excludes_confirmed(store, fid):
    await seed(store, fid)
    await save(store, fid, "d1", EntryKind.OTHER_EXPENSE, amount_paise=100)
    assert await store.open_drafts(fid, NOW) == []


async def test_worker_terms_draft_creates_party_with_terms(store, fid):
    await store.put_farmer(Farmer(id=fid, name="S"))
    await save(
        store,
        fid,
        "t1",
        EntryKind.WORKER_TERMS,
        party_id="geeta",
        party_name="Geeta",
        terms_kind="per_unit",
        rate_paise=500,
        unit="kg",
        start_date="2026-11-01",
    )
    party = await store.get_party(fid, "geeta")
    assert party.name == "Geeta" and party.terms.rate_paise == 500


async def test_confirm_refuses_a_draft_amended_since_the_confirmed_version(store, fid):
    await seed(store, fid)
    d = draft(fid, "v1", EntryKind.LABOUR_ADVANCE, party_id="ramu", amount_paise=40000)
    await store.put_draft(d.model_copy(update={"card_version": 2}), NOW)
    with pytest.raises(DraftVersionMismatch):
        await store.confirm_draft(fid, "v1", NOW, expected_version=1)
    assert await store.list_entries(fid) == []
    entry = await store.confirm_draft(fid, "v1", NOW, expected_version=2)
    assert entry.amount_paise == 40000


async def _attendance_draft(store, fid):
    lines = [
        {"party_id": "ramu", "kind": "work_day", "attendance": "present", "amount_paise": 30000},
        {"party_id": "geeta", "kind": "piece_work", "qty": "40", "unit": "kg",
         "rate_paise": 500, "amount_paise": 20000},
    ]  # fmt: skip
    terms = WorkerTerms(
        kind=TermsKind.PER_UNIT, rate_paise=500, unit="kg", start_date=date(2026, 11, 1)
    )
    geeta = Party(id="geeta", name="Geeta", kind=PartyKind.LABOURER, terms=terms)
    await store.put_party(fid, geeta)
    await store.put_draft(draft(fid, "att", EntryKind.WORK_DAY, lines=lines), NOW)
    return await store.confirm_draft(fid, "att", NOW)


async def test_multi_line_draft_feed_carries_total_and_every_party(store, fid):
    await seed(store, fid)
    await _attendance_draft(store, fid)
    (item,) = await store.list_feed(fid)
    assert item.params["amount_paise"] == 50000
    assert item.params["party_ids"] == ["ramu", "geeta"]
    for pid in ("ramu", "geeta"):  # every line's party is touched, not only the first
        assert (await store._b.get(f"farmers/{fid}/parties/{pid}"))["last_entry_at"] == NOW


async def test_void_group_voids_all_active_lines_once_and_reports_only_those(store, fid):
    await seed(store, fid)
    first = await _attendance_draft(store, fid)
    second_id = f"{first.id}-1"
    assert (await store.get_entry(fid, second_id)).amount_paise == 20000
    voided = await store.void_entry_group(fid, second_id, NOW)  # any line voids the whole Draft
    assert sorted(e.amount_paise for e in voided) == [20000, 30000]
    assert (await store.get_balance(fid, "geeta")).balance_paise == 0
    assert await store.void_entry_group(fid, first.id, NOW) == []  # nothing left to void


async def test_void_group_skips_lines_voided_earlier(store, fid):
    await seed(store, fid)
    first = await _attendance_draft(store, fid)
    await store.void_entry(fid, f"{first.id}-1", NOW)
    voided = await store.void_entry_group(fid, first.id, NOW)
    assert [e.amount_paise for e in voided] == [30000]
