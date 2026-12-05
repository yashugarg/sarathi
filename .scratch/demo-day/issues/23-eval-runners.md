# 23: Eval runners

**What to build:**

- `evals/run_text_evals.py`: runs every dataset case through the **same `LIVE_MODEL`**, prompt builder and Tool registry via `VoiceProvider`, sending a text turn and discarding audio output (not a different text model), records the Tool calls without executing writes, and scores intent accuracy and slot accuracy (Party, amount, kind) per dataset. It writes a markdown report and exits non-zero below the threshold (default 85% intent, 90% amount).
- `evals/run_audio_smoke.py`: streams the recorded clips through the deployed WebSocket and checks the Tool calls from the logs.
- `make evals`.

Record the 15–20 clips from `evals/audio/SCRIPTS.md` (two voices, one with background noise).

**Blocked by:** 10, 23a

**Status:** in-review

**Owns:** `evals/*.py`, `evals/audio/`, the `evals` target in `Makefile`

**Refs:** PRD NF-16, NF-19, NF-21; HLD §18

- [x] The text eval runs against the datasets and produces a report with per-case failures
- [x] The text eval uses the same model, prompt and Tool definitions as the live path (one shared builder, no copy)
- [x] The audio evals also report confirm-gate decisions (including deliberate "नहीं" clips) and spoken-number mismatches
- [x] Audio evals are the release gate: `make evals` fails a demo build below threshold
- [ ] Audio smoke passes ≥ 80% of clips on the deployed service; results recorded in Comments
- [x] Results from the first full run recorded in Comments, with the worst five cases

## Comments

Built `evals/run_text_evals.py` (+ `scoring.py`), `evals/run_audio_smoke.py`, `evals/audio/manifest.yaml`, `make evals` (scorer tests, then both runners; each prints what it skipped without credentials) and `make evals-live` (release gate: `--require --live`, fails on any skip or below threshold). Tests in `evals/tests/` (25, fakes only). Cases with `credit`, `note_mentions` or `asked_date` are skipped as "open question" (9 cases); open_screen is scored on the screen id only.
Left: the 28 audio clips are not recorded (SCRIPTS.md) and the audio smoke has not run against the deployed service (needs a Firebase ID token), so "Audio smoke passes >= 80%" stays unticked; the "make evals fails below threshold" box is ticked for the code path, unverified on live audio. The audio runner reads tool names and spoken-number mismatches from Cloud Logging by session id (`gcloud logging read`).

First full text run (gemini-3.8-live, Vertex us-central1, 133 scored, 9 skipped): intent 93%, slots 82%, amount 100% (42/42): PASS at 85/90. hisaab 94%/87%, mandi 100%/71%, roundup_misc 79%/64%. Worst five, all real Tool/prompt gaps rather than scoring noise:
1. m02, m03, m04, m06, m07, m09: `get_prices_today` has no mandi arg, so "Indore mein" questions cannot carry the mandi (dataset expects `mandi_ids`).
2. r04, r05, r07: "show price/ledger/briefing on screen" answered with the read Tool, not `open_screen` (r05 get_balance, r07 get_daily_roundup, r04 get_prices_today).
3. r06, r08: `open_screen` takes `hisaab`/`briefing`, canonical ids are `farm_books`/`briefing_player` (Screen literal in `coordinator/core.py`).
4. h23, h24, h26: diesel/tractor-rent drafts leave `kind` empty (no `other_expense` in the hisaab_draft kind enum); h24 category `tractor` not `equipment_rent`.
5. h55, h59, h60, h61, h100: "X ko 500 diye" is drafted with kind guessed/empty-party rather than asking; h42/h44 return Latin names ("Kamala") for new workers; h83 category `डीज़ल` not `diesel`.

- 23b (follow-up, branch t/23b-eval-fixes): first real-model eval run found five gaps, fixed in tools/prompts: `hisaab_draft` kind enum now has `other_expense`/`other_income`; `get_prices_today` takes optional `mandi`; "show/dikhao" rule for `open_screen` in persona; clarify-don't-guess for ambiguous "X ko 500 diye"; Devanagari names for hi.
- Not re-run against the real model (no eval run from this branch); re-run r04, r05, r07 and the diesel/"500 diye" cases after merge. The persona rule uses the PR #30 screen ids; the `Screen` Literal in coordinator/core.py is still the old one until #30 lands.
