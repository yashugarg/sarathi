# protocol/

The app↔server contract (HLD §8). The JSON Schemas are the source of truth; `server/sarathi/gateway/protocol.py` (pydantic) and `apps/mobile/lib/core/protocol/` (Dart) mirror them. A change updates the schema, the fixtures and both sides in one PR (invariant 8).

- `ws_messages.schema.json`: every WebSocket text frame, client→server and server→client. Frames are `{type, id, ts, ...}`.
- `cards.schema.json`: one payload schema per `card_type` (HLD §8.3). The `card` message carries `{card_id, card_type, payload, replaces?}`; the payload schema is picked by `card_type`.
- `fixtures/ws/` and `fixtures/cards/`: at least one full message per type. Card fixtures are named `<card_type>.<locale>.json`. Both sides' contract tests load every file, validate it (server) and round-trip it.

## Conventions

- Money is integer paise (`*_paise`). Percentages and quantities are plain numbers.
- Dates are `YYYY-MM-DD` and timestamps ISO 8601 with `+05:30` (IST).
- Card payloads carry structured values plus `speak`, `as_of` and `source`. Visible labels come from the app's ARB files. Content names travel as `names{hi,en}`.
- `session.start` carries `locale` (`hi` | `en`). The server's `speak`, `error.message` and notices follow that Session locale.

## Binary audio frames

Binary WebSocket frames carry audio only, never JSON.

- Up (app→server): PCM16 little-endian, 16 kHz, mono, about 40 ms per frame (1,280 bytes). Sent only between `session.start` and `session.end`.
- Down (server→app): PCM16 little-endian, 24 kHz, mono, the model's speech. `interrupted` means flush playback now.

Audio is streamed and never stored (NF-9).

## Hold-to-talk

`activity.start` and `activity.end` mark the farmer's turn when the server runs with `LIVE_HOLD_TO_TALK=true` (automatic VAD off). The app has no switch for it today, so both messages are defined, tested and supported by both sides, but unused (HLD §6.2).

## Versioning

There is one protocol version, carried by `session.start.client_version` (the app build). During Demo Day we change the contract only additively: new optional fields and new message or card types. The schemas use `additionalProperties: false`, so both sides ship together. A breaking change needs a new `/v2` socket path and a note in the PR.

## Confirm taps and unknown types

`ui.action` with `action: confirm` must carry `card_version`, the version of the card the farmer saw (HLD 9.2). The server refuses a version older than the draft's current one.

The Dart parser maps unknown server message and card types to `UnknownServerMessage` / `UnknownCardPayload` (logged, ignorable) so a newer server does not crash an older app.
