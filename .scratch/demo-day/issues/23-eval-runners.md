# 23: Eval runners

**What to build:**

- `evals/run_text_evals.py`: runs every dataset case through the **same `LIVE_MODEL`**, prompt builder and Tool registry via `VoiceProvider`, sending a text turn and discarding audio output (not a different text model), records the Tool calls without executing writes, and scores intent accuracy and slot accuracy (Party, amount, kind) per dataset. It writes a markdown report and exits non-zero below the threshold (default 85% intent, 90% amount).
- `evals/run_audio_smoke.py`: streams the recorded clips through the deployed WebSocket and checks the Tool calls from the logs.
- `make evals`.

Record the 15–20 clips from `evals/audio/SCRIPTS.md` (two voices, one with background noise).

**Blocked by:** 10, 23a

**Status:** ready-for-agent

**Owns:** `evals/*.py`, `evals/audio/`, the `evals` target in `Makefile`

**Refs:** PRD NF-16, NF-19, NF-21; HLD §18

- [ ] The text eval runs against the datasets and produces a report with per-case failures
- [ ] The text eval uses the same model, prompt and Tool definitions as the live path (one shared builder, no copy)
- [ ] The audio evals also report confirm-gate decisions (including deliberate "नहीं" clips) and spoken-number mismatches
- [ ] Audio evals are the release gate: `make evals` fails a demo build below threshold
- [ ] Audio smoke passes ≥ 80% of clips on the deployed service; results recorded in Comments
- [ ] Results from the first full run recorded in Comments, with the worst five cases
