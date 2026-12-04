# 10: Coordinator and confirm gate

**What to build:** the layer between voice and Agents:

- **Prompt builder:** persona + hard rules + farmer context snapshot + agent sections (HLD §7.3), assembled from `prompt.md` files.
- **Tool registry:** each Agent registers Tools with pydantic args. The registry validates, injects `ToolContext`, times each call, and splits the result into `for_model` and `card`.
- **Events and Cards:** emits `agent.status`, Card and `navigate` events, and handles the `open_screen` Tool.
- **Session state:** the current-turn transcript buffer (partial and final input-transcription chunks); open Drafts are reloaded from the store and their Cards re-sent on `session.start`.
- **Confirm gate** (ADR-0005, HLD §9.2): `domain/confirm.py` classifies farmer turns as affirm, negate or unclear (per-locale lexicon in `i18n/<locale>/confirm.yaml`, negation wins); `spoken_ok_at` and `card_version` are kept on the Draft; there is a 1.5 s wait for transcription when a confirm races ahead; a reusable check that Hisaab calls.
- **Spoken-number check** (HLD §9.4): compare `numbers[]` from Tool results against the parsed output transcription; on a mismatch, send a correction turn, emit the metric and block voice-confirm for that Draft version.
- **Tool deadlines** (HLD §7.4): 3 s reads (cancel), 8 s writes (no cancel; "still saving"), 15 s diagnosis.
- **Context update turns** after profile or Party changes (HLD §7.2).
- **Tap path:** routes `ui.action` into the same handlers.

Include a stub Agent with one Tool so the whole path is testable before the real Agents land.

**Blocked by:** 07a, 09a (the real model in 09b is not needed: build and test against `FakeVoiceProvider`)

**Status:** done

**Owns:** `server/sarathi/coordinator/` (including `persona.<locale>.md`), `server/sarathi/domain/confirm.py`, `server/sarathi/i18n/*/confirm.yaml`

**Refs:** HLD §7.2–7.4, §9.2; ADR-0003, ADR-0005; PRD V-3, V-5, V-7, R-7, X-1, X-2

- [x] Integration test: a scripted Tool call → Card event to the client + compact `for_model` to the provider; `agent.status` working→done around it
- [x] Invalid args → a typed Tool error with a Hindi `speak`, and no exception reaches the provider
- [x] Confirm gate unit tests: "नहीं", "हाँ… नहीं" and "नहीं, 400 था" after the Card → rejected; "हाँ जी" → accepted; a "हाँ" said before an amend doesn't confirm the amended version; tap → accepted; double confirm → one Entry
- [x] Race test: `hisaab_confirm` arrives 800 ms before the transcript of "हाँ" → accepted; no transcript within 1.5 s → soft `needs_farmer_yes`
- [x] Reconnect test: drop the WebSocket after the Card is shown, reconnect → the Card is re-sent → "हाँ" → one Entry
- [x] Spoken-number test: a scripted output transcript saying ₹500 for a ₹400 Draft → correction turn sent, voice-confirm blocked, tap still works
- [x] Timeout tests: a slow read Tool → typed timeout with `speak`; a slow write still commits once
- [x] The prompt includes the farmer context snapshot; a snapshot test pins the assembled prompt for the demo farmer
- [x] Adding an Agent = a new package + one registry line (shown by the stub Agent)

## Comments

Built `coordinator/` (registry, gate, prompt, session), `domain/confirm.py`, `i18n/*/confirm.yaml`, a stub Agent (`agents/stub`) and `open_screen`; gateway now relays through a per-connection `ToolSession` (`gateway/tools.py`), runs Tools concurrently, handles `ui.action`/`ui.speak`. Outside "Owns": added `Draft.readback_failed_version` (store/models.py), `Sleep`/`Unawaited` script steps (voice/fake.py), `gateway/results.py` (Card/ToolResult, so agents avoid importing voice), `coordinator.yaml` strings.
Left: `numbers[]` carries paise amounts only (dates/quantities unchecked); main.py wires `Coordinator(memory_store())` until 09b swaps in Firestore; real Hisaab (13) must call `ctx.gate.commit` and bump `card_version` on amend.
