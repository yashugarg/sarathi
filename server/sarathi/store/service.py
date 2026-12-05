"""Repositories over a Backend, plus the save-Entry and void-Entry transactions (HLD §9.1, §9.2).

Callers (tools, gateway, jobs) use `Store` only; Firestore and memory differ in `Backend`.
The confirm *gate* (spoken_ok_at, card_version, read-back) is checked by the caller before
`confirm_draft`; this module only commits.
"""

import hashlib
from datetime import date, datetime
from decimal import Decimal
from enum import Enum
from typing import Any, TypeVar

from pydantic import BaseModel

from sarathi.domain.ledger import (
    Entry,
    EntryKind,
    EntryStatus,
    Party,
    PartyBalance,
    PartyKind,
    SeasonSummary,
    project,
)
from sarathi.domain.workers import WorkerTerms
from sarathi.store.backend import Backend, Doc, Txn
from sarathi.store.errors import DraftIncomplete, DraftNotOpen, DraftVersionMismatch, NotFound
from sarathi.store.models import (
    DRAFT_TTL,
    Briefing,
    Crop,
    Diagnosis,
    Draft,
    DraftStatus,
    Farmer,
    FeedItem,
    Mandi,
    Plot,
    PriceSeries,
    PricesToday,
)

M = TypeVar("M", bound=BaseModel)

DEFAULT_SEASON = "current"
_ENTRY_FIELDS = set(Entry.model_fields)


def entry_id_for(draft_id: str) -> str:
    """Idempotency key (NF-6): the same Draft always maps to the same Entry."""
    return hashlib.sha256(draft_id.encode()).hexdigest()[:20]


def _plain(v: Any) -> Any:
    # datetimes stay real (Firestore Timestamps, so a TTL policy can fire); the rest is JSON-form
    if isinstance(v, datetime):
        return v
    if isinstance(v, dict):
        return {k: _plain(x) for k, x in v.items()}
    if isinstance(v, list):
        return [_plain(x) for x in v]
    if isinstance(v, date):
        return v.isoformat()
    if isinstance(v, Decimal):
        return str(v)
    if isinstance(v, Enum):
        return v.value
    return v


def _dump(model: BaseModel) -> Doc:
    return _plain(model.model_dump())


def _farmer(farmer_id: str) -> str:
    return f"farmers/{farmer_id}"


class Store:
    def __init__(self, backend: Backend) -> None:
        self._b = backend

    @property
    def backend(self) -> Backend:
        return self._b

    # --- generic helpers ---

    async def _put(self, path: str, model: BaseModel, merge: bool = False) -> None:
        await self._b.set(path, _dump(model), merge=merge)

    async def _get(self, path: str, cls: type[M]) -> M | None:
        doc = await self._b.get(path)
        return cls.model_validate(doc) if doc is not None else None

    async def _list(self, collection: str, cls: type[M], **kw: Any) -> list[M]:
        return [cls.model_validate(d) for d in await self._b.list(collection, **kw)]

    # --- farmers, plots ---

    async def put_farmer(self, farmer: Farmer) -> None:
        await self._put(_farmer(farmer.id), farmer)

    async def get_farmer(self, farmer_id: str) -> Farmer | None:
        return await self._get(_farmer(farmer_id), Farmer)

    async def list_farmers(self) -> list[Farmer]:
        return await self._list("farmers", Farmer)

    async def put_plot(self, farmer_id: str, plot: Plot) -> None:
        await self._put(f"{_farmer(farmer_id)}/plots/{plot.id}", plot)

    async def list_plots(self, farmer_id: str) -> list[Plot]:
        return await self._list(f"{_farmer(farmer_id)}/plots", Plot)

    # --- parties (projection fields are written only by the transactions) ---

    async def put_party(self, farmer_id: str, party: Party) -> None:
        # merge keeps the projected balance fields of an existing Party
        await self._put(f"{_farmer(farmer_id)}/parties/{party.id}", party, merge=True)

    async def get_party(self, farmer_id: str, party_id: str) -> Party | None:
        return await self._get(f"{_farmer(farmer_id)}/parties/{party_id}", Party)

    async def list_parties(self, farmer_id: str) -> list[Party]:
        return await self._list(f"{_farmer(farmer_id)}/parties", Party)

    async def get_balance(self, farmer_id: str, party_id: str) -> PartyBalance | None:
        return await self._get(f"{_farmer(farmer_id)}/parties/{party_id}", PartyBalance)

    # --- drafts ---

    async def put_draft(self, draft: Draft, now: datetime) -> Draft:
        """Create or change a Draft; every change restarts the 15-minute TTL."""
        stored = draft.model_copy(
            update={
                "created_at": draft.created_at or now,
                "updated_at": now,
                "expires_at": now + DRAFT_TTL,
            }
        )
        await self._put(f"{_farmer(draft.farmer_id)}/drafts/{draft.id}", stored)
        return stored

    async def get_draft(self, farmer_id: str, draft_id: str) -> Draft | None:
        return await self._get(f"{_farmer(farmer_id)}/drafts/{draft_id}", Draft)

    async def open_drafts(self, farmer_id: str, now: datetime) -> list[Draft]:
        """Open and unexpired; independent of any connection (HLD §7.2)."""
        drafts = await self._list(
            f"{_farmer(farmer_id)}/drafts", Draft, where={"status": DraftStatus.OPEN.value}
        )
        live = [d for d in drafts if d.expires_at is None or d.expires_at > now]
        return sorted(live, key=lambda d: d.created_at or now)

    # --- entries, summaries, feed ---

    async def get_entry(self, farmer_id: str, entry_id: str) -> Entry | None:
        return await self._get(f"{_farmer(farmer_id)}/entries/{entry_id}", Entry)

    async def list_entries(self, farmer_id: str, season_id: str | None = None) -> list[Entry]:
        where = {"season_id": season_id} if season_id else None
        return await self._list(f"{_farmer(farmer_id)}/entries", Entry, where=where)

    async def get_summary(self, farmer_id: str, season_id: str) -> SeasonSummary | None:
        return await self._get(f"{_farmer(farmer_id)}/summaries/{season_id}", SeasonSummary)

    async def list_feed(self, farmer_id: str, limit: int = 20) -> list[FeedItem]:
        return await self._list(
            f"{_farmer(farmer_id)}/feed", FeedItem, order_by="ts", descending=True, limit=limit
        )

    async def add_feed_item(self, farmer_id: str, item: FeedItem) -> None:
        await self._put(f"{_farmer(farmer_id)}/feed/{item.id}", item)

    # --- save-Entry and void-Entry transactions ---

    async def confirm_draft(
        self,
        farmer_id: str,
        draft_id: str,
        now: datetime,
        *,
        source: str = "tap",
        utterance_text: str | None = None,
        expected_version: int | None = None,
    ) -> Entry:
        """Draft -> Entry, projections and Feed item in one transaction. Idempotent (NF-6).

        `expected_version` is the card_version the farmer confirmed; an amend since then is
        refused inside the transaction (defence in depth behind the confirm gate).
        """
        base = _farmer(farmer_id)
        entry_id = entry_id_for(draft_id)

        async def txn(t: Txn) -> Entry:
            raw = await t.get(f"{base}/drafts/{draft_id}")
            if raw is None:
                raise NotFound(f"draft {draft_id}")
            draft = Draft.model_validate(raw)
            if draft.status == DraftStatus.CONFIRMED:
                existing = await t.get(f"{base}/entries/{entry_id}")
                if existing is None:
                    raise NotFound(f"entry {entry_id} of confirmed draft {draft_id}")
                return Entry.model_validate(existing)
            if expected_version is not None and draft.card_version != expected_version:
                raise DraftVersionMismatch(
                    f"draft {draft_id} is v{draft.card_version}, confirmed v{expected_version}"
                )
            if draft.status != DraftStatus.OPEN or (draft.expires_at and draft.expires_at <= now):
                raise DraftNotOpen(f"draft {draft_id} is {draft.status}")
            if draft.missing:
                raise DraftIncomplete(f"draft {draft_id} missing {draft.missing}")

            farmer_doc = await t.get(base)
            season_default = (farmer_doc or {}).get("current_season_id") or DEFAULT_SEASON
            entry_fields = {k: v for k, v in draft.fields.items() if k in _ENTRY_FIELDS}
            entry_fields.setdefault("season_id", season_default)
            # An attendance Draft holds one line per Worker; each becomes its own Entry (H-20).
            # The first keeps the Draft's idempotency id, the rest are `<id>-<n>`.
            entries_new = [
                Entry.model_validate(
                    {
                        **entry_fields,
                        **{k: v for k, v in line.items() if k in _ENTRY_FIELDS},
                        "id": entry_id if i == 0 else f"{entry_id}-{i}",
                        "kind": line.get("kind", draft.kind),
                    }
                )
                for i, line in enumerate(draft.fields.get("lines") or [{}])
            ]
            entry = entries_new[0]

            entry_docs = await t.list(f"{base}/entries")
            party_docs = await t.list(f"{base}/parties")
            parties = [Party.model_validate(d) for d in party_docs]

            if draft.kind == EntryKind.WORKER_TERMS:
                parties = _with_terms(parties, draft)
                party = next(p for p in parties if p.id == entry.party_id)
                t.set(f"{base}/parties/{party.id}", _dump(party), merge=True)

            entries = [Entry.model_validate(d) for d in entry_docs] + entries_new
            for e in entries_new:
                doc = {
                    **_dump(e),
                    "month": e.date.strftime("%Y-%m"),
                    "source": source,
                    "utterance_text": utterance_text,
                    "draft_id": draft_id,
                    "created_at": now,
                    **{
                        k: draft.fields[k]  # worker_terms keeps its terms on the Entry
                        for k in ("terms_kind", "start_date", "end_date")
                        if k in draft.fields
                    },
                }
                t.set(f"{base}/entries/{e.id}", doc)
            t.set(
                f"{base}/drafts/{draft_id}",
                {
                    **_dump(draft),
                    "status": DraftStatus.CONFIRMED.value,
                    "updated_at": now,
                },
            )
            party_ids = list(dict.fromkeys(e.party_id for e in entries_new if e.party_id))
            _write_projections(t, base, entries, parties, entry.season_id, now, touched=party_ids)
            feed = FeedItem(
                id=f"entry-{entry_id}",
                agent="hisaab",
                kind="entry_saved",
                params={
                    "entry_id": entry_id,
                    "entry_kind": entry.kind.value,
                    "amount_paise": sum(e.amount_paise for e in entries_new),  # the whole Draft
                    "party_id": entry.party_id,
                    "party_ids": party_ids,
                },
                card_type="entry_saved",
                ts=now,
            )
            t.set(f"{base}/feed/{feed.id}", _dump(feed))
            return entry

        return await self._b.transaction(txn)

    async def void_entry(
        self, farmer_id: str, entry_id: str, now: datetime, reason: str | None = None
    ) -> Entry:
        """Mark an Entry voided and recompute Balances and the Season summary (H-8)."""
        base = _farmer(farmer_id)

        async def txn(t: Txn) -> Entry:
            raw = await t.get(f"{base}/entries/{entry_id}")
            if raw is None:
                raise NotFound(f"entry {entry_id}")
            entry_docs = await t.list(f"{base}/entries")
            party_docs = await t.list(f"{base}/parties")
            voided_doc = {
                **raw,
                "status": EntryStatus.VOIDED.value,
                "voided_at": now,
                "voided_reason": reason,
            }
            t.set(f"{base}/entries/{entry_id}", voided_doc)
            entries = [
                Entry.model_validate(voided_doc if d["id"] == entry_id else d) for d in entry_docs
            ]
            voided = next(e for e in entries if e.id == entry_id)
            parties = [Party.model_validate(d) for d in party_docs]
            _write_projections(
                t,
                base,
                entries,
                parties,
                voided.season_id,
                now,
                touched=[voided.party_id] if voided.party_id else [],
            )
            feed = FeedItem(
                id=f"void-{entry_id}",
                agent="hisaab",
                kind="entry_voided",
                params={"entry_id": entry_id, "amount_paise": voided.amount_paise},
                card_type="entry_voided",
                ts=now,
            )
            t.set(f"{base}/feed/{feed.id}", _dump(feed))
            return voided

        return await self._b.transaction(txn)

    async def void_entry_group(
        self, farmer_id: str, entry_id: str, now: datetime, reason: str | None = None
    ) -> list[Entry]:
        """Void every still-active Entry saved by the same Draft as `entry_id`, in one transaction.

        Returns only what this call voided, so a spoken total never counts a line twice (H-3).
        """
        base = _farmer(farmer_id)

        async def txn(t: Txn) -> list[Entry]:
            raw = await t.get(f"{base}/entries/{entry_id}")
            if raw is None:
                raise NotFound(f"entry {entry_id}")
            entry_docs = await t.list(f"{base}/entries")
            party_docs = await t.list(f"{base}/parties")
            draft_id = raw.get("draft_id")
            active = EntryStatus.ACTIVE.value
            group = {
                d["id"]
                for d in entry_docs
                if d.get("status", active) == active
                and (d["id"] == entry_id or (draft_id and d.get("draft_id") == draft_id))
            }
            docs = [
                {**d, "status": EntryStatus.VOIDED.value, "voided_at": now, "voided_reason": reason}
                if d["id"] in group
                else d
                for d in entry_docs
            ]
            for d in docs:
                if d["id"] in group:
                    t.set(f"{base}/entries/{d['id']}", d)
            entries = [Entry.model_validate(d) for d in docs]
            voided = [e for e in entries if e.id in group]
            if not voided:
                return []
            parties = [Party.model_validate(d) for d in party_docs]
            party_ids = list(dict.fromkeys(e.party_id for e in voided if e.party_id))
            _write_projections(t, base, entries, parties, voided[0].season_id, now, party_ids)
            feed = FeedItem(
                id=f"void-{entry_id}",
                agent="hisaab",
                kind="entry_voided",
                params={
                    "entry_id": entry_id,
                    "amount_paise": sum(e.amount_paise for e in voided),
                },
                card_type="entry_voided",
                ts=now,
            )
            t.set(f"{base}/feed/{feed.id}", _dump(feed))
            return voided

        return await self._b.transaction(txn)

    # --- diagnoses, briefings ---

    async def put_diagnosis(self, farmer_id: str, d: Diagnosis) -> None:
        await self._put(f"{_farmer(farmer_id)}/diagnoses/{d.id}", d)

    async def get_diagnosis(self, farmer_id: str, diag_id: str) -> Diagnosis | None:
        return await self._get(f"{_farmer(farmer_id)}/diagnoses/{diag_id}", Diagnosis)

    async def list_diagnoses(self, farmer_id: str) -> list[Diagnosis]:
        return await self._list(f"{_farmer(farmer_id)}/diagnoses", Diagnosis)

    async def put_briefing(self, farmer_id: str, b: Briefing) -> None:
        await self._put(f"{_farmer(farmer_id)}/briefings/{b.date.isoformat()}", b)

    async def get_briefing(self, farmer_id: str, day: str) -> Briefing | None:
        return await self._get(f"{_farmer(farmer_id)}/briefings/{day}", Briefing)

    # --- reference data and prices ---

    async def put_mandi(self, m: Mandi) -> None:
        await self._put(f"mandis/{m.id}", m)

    async def get_mandi(self, mandi_id: str) -> Mandi | None:
        return await self._get(f"mandis/{mandi_id}", Mandi)

    async def list_mandis(self) -> list[Mandi]:
        return await self._list("mandis", Mandi)

    async def put_crop(self, c: Crop) -> None:
        await self._put(f"crops/{c.id}", c)

    async def get_crop(self, crop_id: str) -> Crop | None:
        return await self._get(f"crops/{crop_id}", Crop)

    async def list_crops(self) -> list[Crop]:
        return await self._list("crops", Crop)

    async def put_price_series(self, s: PriceSeries) -> None:
        await self._put(f"price_series/{s.crop_id}_{s.mandi_id}", s)

    async def get_price_series(self, crop_id: str, mandi_id: str) -> PriceSeries | None:
        return await self._get(f"price_series/{crop_id}_{mandi_id}", PriceSeries)

    async def put_prices_today(self, p: PricesToday) -> None:
        await self._put(f"prices_today/{p.crop_id}", p)

    async def get_prices_today(self, crop_id: str) -> PricesToday | None:
        return await self._get(f"prices_today/{crop_id}", PricesToday)


def _with_terms(parties: list[Party], draft: Draft) -> list[Party]:
    """worker_terms Draft: create the Party if new, then record its Terms (HLD §9.1)."""
    f = draft.fields
    terms = WorkerTerms.model_validate(
        {
            "kind": f["terms_kind"],
            "amount_paise": f.get("amount_paise"),
            "rate_paise": f.get("rate_paise"),
            "unit": f.get("unit"),
            "start_date": f["start_date"],
            "end_date": f.get("end_date"),
        }
    )
    pid = f["party_id"]
    existing = next((p for p in parties if p.id == pid), None)
    if existing is None:
        party = Party(id=pid, name=f.get("party_name", pid), kind=PartyKind.LABOURER, terms=terms)
        return [*parties, party]
    return [p.model_copy(update={"terms": terms}) if p.id == pid else p for p in parties]


def _write_projections(
    t: Txn,
    base: str,
    entries: list[Entry],
    parties: list[Party],
    season_id: str | None,
    now: datetime,
    touched: list[str],
) -> None:
    # Balances span all seasons; the summary is per Season.
    balances = project(entries, parties).parties
    for pid, bal in balances.items():
        data: Doc = _dump(bal)
        if pid in touched:
            data["last_entry_at"] = now
        t.set(f"{base}/parties/{pid}", data, merge=True)
    season = season_id or DEFAULT_SEASON
    in_season = [e for e in entries if (e.season_id or DEFAULT_SEASON) == season]
    summary = project(in_season, parties).summary
    t.set(f"{base}/summaries/{season}", {**_dump(summary), "updated_at": now})
