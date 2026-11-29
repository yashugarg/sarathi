# 03: Protocol contracts

**What to build:** turn HLD §8 into the contract both sides build against. Write `protocol/ws_messages.schema.json` (every client→server and server→client message) and `protocol/cards.schema.json` (every P0 card type in HLD §8.3, each with `speak`, `as_of` and `source`). Add at least one fixture per message and card type under `protocol/fixtures/`, using realistic Hindi demo data from PRD §8. Add matching pydantic models (server) and Dart models with JSON (de)serialisation (app), plus contract tests on both sides that load every fixture and round-trip it.

**Blocked by:** 01, 02

**Status:** ready-for-human (main session; everyone depends on it, so review it closely)

**Owns:** `protocol/`, `server/sarathi/gateway/protocol.py`, `apps/mobile/lib/core/protocol/`

**Refs:** HLD §8; ADR-0002; invariant 8 in `CLAUDE.md`

- [ ] Every message and card type in HLD §8 has a schema and at least one fixture
- [ ] Server contract test: every fixture validates against its schema and round-trips through pydantic
- [ ] App contract test: every fixture parses into Dart models and serialises back equal
- [ ] `session.start` carries `locale`; Card payloads carry structured values plus `speak` only (visible labels come from app ARB), and fixtures exist in `hi` and `en` for at least `entry_confirm` and `price_today`
- [ ] Money fields are integer paise; dates are ISO strings in IST
- [ ] A short `protocol/README.md` explains binary audio frames (PCM16 16 kHz up, 24 kHz down) and versioning
