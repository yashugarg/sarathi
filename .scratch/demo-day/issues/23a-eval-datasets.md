# 23a: Eval datasets

**What to build:** the Hindi and Hinglish test sets that pin Sarathi's behaviour:

- `evals/hisaab_utterances.yaml`: ≥ 60 cases;
- `evals/mandi_utterances.yaml`: ≥ 20 cases;
- `evals/roundup_misc.yaml`: ≥ 10 cases (Roundup, navigation, out-of-scope).

Each case gives the utterance, the farmer context id (demo seed), the expected Tool name and key args (Party, amount in paise, kind, crop, Mandi), or `expect: clarify` with the expected missing field.

Cover these:

- code-mixing ("रामू को 500 rupees advance दिए");
- number forms ("ढाई हज़ार", "पंद्रह सौ");
- Malwi-flavoured phrasing;
- ambiguous names;
- missing amounts;
- corrections;
- multi-Worker attendance;
- Sales with deductions mentioned;
- price questions by Mandi and date;
- ~10 English and Hinglish cases, since `en` is a supported locale;
- a confirm-reply set (≥ 30 replies to a read-back, labelled affirm / negate / unclear, e.g. "हाँ", "हां जी कर दो", "नहीं", "हाँ… नहीं रुको", "नहीं 400", "हम्म") for `domain/confirm.py`.

Also write 15–20 short scripts for audio recording (ticket 23 records them).

**Blocked by:** None (can start immediately)

**Status:** in-review

**Owns:** `evals/*.yaml`, `evals/audio/SCRIPTS.md`

**Refs:** PRD NF-16, NF-19, V-5, H-1, H-5; HLD §18

- [x] ≥ 90 cases in total, ≥ 20% of them expecting a clarify
- [x] Every expected arg is consistent with `seed/demo_farmer.yaml` names (or that file's planned names, if ticket 07b isn't merged yet)
- [x] A schema validation test over the YAML files passes

## Comments

- Counts: `hisaab_utterances.yaml` 102 cases (28 clarify), `mandi_utterances.yaml` 26 (6), `roundup_misc.yaml` 14 (2), `confirm_replies.yaml` 48 replies (20 affirm, 18 negate, 10 unclear). Utterance cases total 142, 36 expecting clarify (25.4%). English or Hinglish cases: more than 10 across the three files. `evals/audio/SCRIPTS.md` has 18 scripts, each pointing at an eval case ID.
- Test: `server/tests/unit/test_eval_datasets.py` (runs under `make test`). It checks tool and arg names against a copy of HLD §7.4, whole-rupee integer paise, names against `evals/demo_context.yaml`, and the clarify ratio. Added `pyyaml` as a runtime dependency (the i18n YAML files need it anyway).
- Names: `seed/demo_farmer.yaml` doesn't exist yet. HLD §19 and ticket 07b pin Ramesh ji, Ramu (daily, ₹300 per ticket 05), Shyam (yearly ₹60,000), Geeta (per-unit), one Dealer and Indore/Dewas. Not pinned anywhere, so defined in `evals/demo_context.yaml`: the dealer "गुप्ता", the trader "अग्रवाल", a second labourer "रामू यादव" (only in context `demo_ramesh_two_ramus`, for ambiguous-name cases), new workers भूरा/कमला/सुरेश, and Ujjain as the third mandi. Ticket 07b should use these or this file should change.
- Tool assumptions: amounts are integer paise under the HLD arg names (`amount`, `rate`, `amount_or_rate`); HLD §15.1 shows rupees in a diagram. `hisaab_draft` has no `credit` or `deductions` arg, so udhaar is asserted as a case-level `credit` flag and deductions as `note_mentions` (expected in `note`). The price tools take no date, so "कल का भाव" expects `get_price_trend(window=7)` with the day in `asked_date`. Screen ids other than `price_analysis` (`farm_books`, `worker_ledger`, `briefing_player`, `home`, `diagnosis`) are my snake_case guesses. `hisaab_amend` cases use a `state.open_draft` and expect `changes` with the HLD arg names.
- Confirm labels follow HLD §9.2 literally: negation wins and any number (digit or word) is a correction, so "ठीक है, हज़ार लिखो" is negate.
- Malwi lines (h15–h18, m04) need a native-speaker review before the labels are trusted.
