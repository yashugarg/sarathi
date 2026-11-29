# Monorepo with one server deployable

The Flutter app, the Python server, the `protocol/` contract, infra, seed data and evals live in one repo, and the server ships as a single Cloud Run service (`sarathi-api`). Agents, ingestion and briefing are modules and HTTP-triggered jobs inside it, not separate services. With two developers and a nine-day runway, atomic contract changes and a single deploy beat service isolation. Module boundaries (`domain/`, `agents/`, `voice/`) are enforced by import rules so services can be split out later without rewrites.

**Considered options:** separate app and server repos; a microservice per agent. Both were rejected, because each adds network hops inside every voice turn and doubles the coordination cost.
