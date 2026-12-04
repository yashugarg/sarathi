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

**Status:** done

**Owns:** `evals/*.yaml`, `evals/audio/SCRIPTS.md`

**Refs:** PRD NF-16, NF-19, V-5, H-1, H-5; HLD §18

- [x] ≥ 90 cases in total, ≥ 20% of them expecting a clarify
- [x] Every expected arg is consistent with `seed/demo_farmer.yaml` names (or that file's planned names, if ticket 07b isn't merged yet)
- [x] A schema validation test over the YAML files passes

## Comments

142 utterance cases (25.4% clarify) + 48 confirm replies + 18 audio scripts; `server/tests/unit/test_eval_datasets.py` and `pyyaml` sit outside Owns because the schema-test AC needs them.
Names not pinned by the HLD live in `evals/demo_context.yaml` (07b should match); open tool questions (credit/deductions on `hisaab_draft`, dated price asks, screen ids) and the Malwi read of h15–h18, m04 are listed on PR #3.
