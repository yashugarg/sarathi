# evals/

Hindi test sets and the runners that score Sarathi against them (HLD §18, PRD NF-16, NF-19, NF-20).

| File                                   | What                                                                     |
| -------------------------------------- | ------------------------------------------------------------------------ |
| `hisaab_utterances.yaml`, `mandi_utterances.yaml`, `roundup_misc.yaml` | Utterance → expected Tool and key args (142 cases, about a quarter expect a clarifying question) |
| `confirm_replies.yaml`                 | Farmer replies → expected confirm-gate decision (48 cases)               |
| `demo_context.yaml`                    | The farmer context the cases assume; `seed/demo_farmer.yaml` matches it   |
| `audio/SCRIPTS.md`, `audio/manifest.yaml` | 18 scripts for the live-audio smoke, and the checks per turn          |
| `crop_photos/labels.yaml`              | 18 candidate crop photos with labels; no image is committed              |
| `run_text_evals.py`, `scoring.py`      | Text-mode intent evals                                                   |
| `run_audio_smoke.py`                   | Audio smoke against the deployed service (the release gate)              |
| `run_crop_evals.py`                    | Crop photo eval                                                          |
| `tests/`                               | Scorer and runner tests (fakes only)                                     |

Reports go to `evals/reports/` (gitignored).

## Running

All runners run from `server/`, so they use its environment and credentials.

| Command | What it does |
| ------- | ------------ |
| `make evals` | Runs the scorer tests, then both runners. Without credentials each runner says what it skipped and exits 0. |
| `make evals-live` | The release gate: `make evals` with `--require --live`. Fails on any skip or below threshold. |
| `cd server && uv run python ../evals/run_text_evals.py --live [--only mandi_utterances] [--limit 10]` | Text evals only. Needs Vertex credentials (`gcloud auth application-default login`). |
| `cd server && uv run python ../evals/run_crop_evals.py [--min-top3 0.6]` | Crop photo eval. Not part of `make evals`. Skips photos that aren't downloaded. |

### Text evals

Each case goes as one text turn to the same `LIVE_MODEL`, through the same `VoiceProvider`, system instruction and Tool registry as the live path. Tool calls are recorded and answered with a stub, so nothing is written. Thresholds: intent ≥ 85% (`--intent-min`), amounts ≥ 90% (`--amount-min`). `EVALS_CONCURRENCY` (default 2) stays low because the Vertex Live quota is small; quota errors are retried.

Cases whose expectations the Tool signatures can't carry yet are skipped as "open question" (9 cases): those with `credit` (the `hisaab_draft` credit argument), `note_mentions` (sale deductions) or `asked_date` (a price on a past date). `open_screen` is scored on the screen id only.

### Audio smoke

Streams recorded clips through `wss://<SERVICE_URL>/v1/live`, then checks each Session's Tool calls and spoken-number mismatches in Cloud Logging, plus the cards and the confirm-gate decision seen on the socket. Pass: 80% of clips (`--threshold`). It needs:

- `SERVICE_URL`: the Cloud Run URL;
- `FIREBASE_ID_TOKEN`: an ID token for a farmer (below);
- `EVALS_AUDIO_DIR`: the folder of clips;
- `gcloud` logged in, for the log check (`EVALS_GCP_PROJECT` overrides the project).

```
cd server
SERVICE_URL=https://... FIREBASE_ID_TOKEN=... EVALS_AUDIO_DIR=~/sarathi-clips \
  uv run python ../evals/run_audio_smoke.py --require [--only S06]
```

Clips live outside git (invariant 7): 16 kHz mono PCM16 WAV, one file per turn, named `<script>_<voice>_<turn>.wav`. The 18 scripts make 28 script runs (some have two voices) and 41 files. `audio/SCRIPTS.md` is the recording plan.

### Getting a test-farmer token

Use a fresh anonymous account with its own sample farm, so the evals never touch `demo_ramesh`. You need the web API key from the Firebase config (`apiKey` in `apps/mobile/lib/firebase_options.dart`, or the Firebase console).

1. Anonymous sign-up:
   `curl -s -X POST "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$WEB_API_KEY" -H 'Content-Type: application/json' -d '{"returnSecureToken":true}'`
   Keep `idToken` and `refreshToken`.
2. Bootstrap the farmer (sets the `farmer_id` claim):
   `curl -s -X POST "$SERVICE_URL/v1/me/bootstrap" -H "Authorization: Bearer $ID_TOKEN"`
3. Refresh the token so it carries the claim:
   `curl -s -X POST "https://securetoken.googleapis.com/v1/token?key=$WEB_API_KEY" -d "grant_type=refresh_token&refresh_token=$REFRESH_TOKEN"`
   The new `id_token` is the one to use.
4. Load the sample farm into that account:
   `curl -s -X POST "$SERVICE_URL/v1/me/sample-farm" -H "Authorization: Bearer $NEW_ID_TOKEN"`

Use the new token as `FIREBASE_ID_TOKEN`, or as `--token` for `server/tools/live_cli.py --ws`. ID tokens last an hour; repeat step 3 for a fresh one. `/v1/me/*` allows 10 calls per minute per account.

Against the local emulators, sign up against the Auth emulator (`http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=any`) and call `make dev` on `:8080`.

### Crop photo eval

Download the photos in `crop_photos/labels.yaml` into `crop_photos/` as `<id>.jpg|jpeg|png` (they are not committed), and have an agronomist confirm the labels. The runner calls `DIAG_MODEL` on Vertex `global` and reports top-1, top-3 and median latency.

## Results

**First real-model text run** (`gemini-3.8-live`, Vertex us-central1, 133 cases scored, 9 skipped): intent 93%, slots 82%, amounts 100% (42/42). **Pass** at the 85/90 thresholds.

| Dataset        | Intent | Slots |
| -------------- | ------ | ----- |
| `hisaab_utterances` | 94% | 87% |
| `mandi_utterances`  | 100% | 71% |
| `roundup_misc`      | 79% | 64% |

That run found five Tool and prompt gaps, all since fixed: `get_prices_today` gained an optional `mandi`; the persona got a "show / dikhao" rule for `open_screen`; `hisaab_draft` gained `other_expense` and `other_income`; the model now asks rather than guesses for an ambiguous "X ko 500 diye"; Hindi Sessions write new names in Devanagari. **The text evals have not been re-run since.** Re-run them, especially r04, r05, r07 (`open_screen`), the diesel and tractor-rent cases (h23, h24, h26) and the "500 diye" cases (h55, h59, h60, h61, h100).

**Not yet run:** the audio smoke (no clips recorded) and the crop photo eval (no photos downloaded).

## Open questions

- The `hisaab_draft` credit and deductions arguments, and price questions about a past date (the 9 skipped cases).
- A native speaker's read of the Malwi lines h15–h18 and m04.
