# 13: Hisaab: money entries

**What to build:** the trust core:

- `find_party`: Devanagari/Latin fuzzy match with aliases, honorifics stripped, and a `clarify` Card when ambiguous;
- `hisaab_draft` for Payment, Advance, Input purchase (cash or Udhaar), Udhaar repayment and Sale;
- `hisaab_amend`, with Cards updated in place via `replaces`;
- `hisaab_confirm` (confirm gate, then the save transaction; a Sale runs the Sale check);
- `hisaab_cancel` and `hisaab_undo` (Void; "last" supported);
- `get_balance`;
- REST tap routes `/v1/drafts/{id}:confirm|cancel` and `/v1/entries/{id}:undo`;
- the prompt section with the clarify-question rules.

**Blocked by:** 10

**Status:** done

**Owns:** `server/sarathi/agents/hisaab/` (entries, parties, balance), REST tap routes

**Refs:** PRD H-1–H-6, H-9, H-18, H-21, V-5; PRD §8 journeys 3–4; HLD §9.2, §10.1, §15.1; ADR-0005

- [x] E2e with `FakeVoiceProvider` reproducing HLD §15.1 exactly: Draft missing kind → clarify → amend → amend 400 → confirm → one Entry of ₹400, Ramu's Balance literal updated, `entry_saved` Card with undo
- [x] "रामू" with two Ramus → `clarify` Card with both; choosing by tap resolves it
- [x] Undo "last" Voids and restores the previous Balance; a tap undo via REST does the same
- [x] A Sale Draft confirmed → the Entry stores the ₹ difference from that day's Modal price (H-21)
- [x] The model calling confirm with no farmer turn in between, or after "नहीं", is rejected with the Hindi "हाँ बोलिए" speak
- [x] Every Hisaab Tool result carries `numbers[]` for the spoken-number check

## Comments

Built `agents/hisaab/` (parties, drafts, cards, tools, REST routes), `i18n/{hi,en}/hisaab.yaml`, prompts; 35 new tests incl. the HLD 15.1 e2e. Also added `Party.aliases` and `Entry.vs_modal_paise` to `domain/ledger.py` (H-5, H-21).
Left: quick-create of a new Party by voice (not in this ticket's list; `party_not_found` just asks again); Draft kind is a placeholder (`other_expense` + `missing: [kind]`) because `Draft.kind` is required.
