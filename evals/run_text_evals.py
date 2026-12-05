"""Text-mode intent evals (ticket 23, HLD §18, PRD NF-16/NF-19).

Every dataset case is sent as one text turn to the same `LIVE_MODEL` through the same
`VoiceProvider`, system-instruction builder and Tool registry the live path uses. Tool calls are
recorded and answered with a stub, so nothing is written. Run from `server/` (see `make evals`):

    uv run python ../evals/run_text_evals.py --live [--only mandi_utterances] [--limit 10]

Without `--live` (or EVALS_LIVE=1) it only says what it skipped and exits 0, so `make evals`
works without credentials. `--require` turns that skip into a failure (release builds).
"""

import argparse
import asyncio
import os
import sys
import uuid
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
import scoring  # noqa: E402

STUB_RESULT = {"status": "ok", "speak": "ठीक है।"}  # writes are never executed in an eval
CASE_TIMEOUT_S = 60.0
CONCURRENCY = int(os.environ.get("EVALS_CONCURRENCY", "2"))  # Vertex Live quota is small
RETRIES = 5  # 'Resource exhausted' (1011) is quota, not a model verdict


def build_context(case: dict[str, Any], contexts: dict[str, Any]) -> dict[str, Any]:
    """The farmer-context snapshot the prompt builder embeds (coordinator.prompt.snapshot shape)."""
    c = contexts[case["context"]]
    farmer = c["farmer"]
    context: dict[str, Any] = {
        "today": scoring.EVAL_TODAY.isoformat(),
        "farmer": {"name": farmer["name"], "main_crop": farmer["main_crop"]},
        "mandis": c["mandi_ids"],
        "parties": [
            {"id": p["id"], "name": p["name"], "kind": p["kind"], "terms": p.get("terms")}
            for p in c["parties"]
        ],
    }
    state = case.get("state") or {}
    if "open_draft" in state:
        d = state["open_draft"]
        context["open_drafts"] = [
            {
                "id": d["id"],
                "kind": d["kind"],
                "card_version": 1,
                "party": d["party"],
                "amount_rupees": d["amount"] / 100,
            }  # fmt: skip
        ]
    if "last_entry" in state:
        e = state["last_entry"]
        context["recent"] = [
            {
                "kind": e["kind"],
                "entry_id": e["id"],
                "party": e["party"],
                "amount_rupees": e["amount"] / 100,
            }  # fmt: skip
        ]
    return context


async def run_case(provider: Any, registry: Any, case: dict[str, Any], contexts: dict[str, Any]):
    from sarathi.coordinator.prompt import build_system_instruction
    from sarathi.voice import ToolCall, ToolSpec, TurnComplete, VoiceConfig

    config = VoiceConfig(
        session_id=uuid.uuid4().hex,
        farmer_id=contexts[case["context"]]["farmer"]["id"],
        mode="talk",
        locale=case["locale"],
        system_instruction=build_system_instruction(
            case["locale"], build_context(case, contexts), registry.agents
        ),
        tools=tuple(ToolSpec(*s) for s in registry.schemas()),
    )
    calls: list[dict[str, Any]] = []
    session = await provider.open(config)
    try:
        await session.send_text(case["utterance"])
        async with asyncio.timeout(CASE_TIMEOUT_S):
            async for event in session.events():
                if isinstance(event, ToolCall):
                    calls.append({"name": event.name, "args": event.args})
                    await session.send_tool_result(event.call_id, event.name, STUB_RESULT)
                elif isinstance(event, TurnComplete):
                    break  # audio and captions are discarded
    finally:
        await session.close()
    return calls


async def run_all(provider: Any, cases: list[dict[str, Any]], contexts: dict[str, Any]):
    from sarathi.coordinator.agents import default_agents
    from sarathi.coordinator.registry import ToolRegistry

    registry = ToolRegistry(default_agents())
    gate = asyncio.Semaphore(CONCURRENCY)

    async def one(case: dict[str, Any]) -> scoring.Result:
        if scoring.skip_reason(case):
            return scoring.score_case(case, [], contexts[case["context"]])
        async with gate:
            try:
                for attempt in range(RETRIES):
                    try:
                        calls = await run_case(provider, registry, case, contexts)
                        break
                    except Exception as e:
                        if "exhausted" not in str(e).lower() or attempt == RETRIES - 1:
                            raise
                        await asyncio.sleep(10 * (attempt + 1))
            except Exception as e:  # a transport failure is a failed case, not a crashed run
                res = scoring.Result(case["id"], case["dataset"], "fail")
                res.reason = f"model session failed: {type(e).__name__}: {e}"
                res.expected = case.get("tool") or case["expect"]
                return res
        return scoring.score_case(case, calls, contexts[case["context"]])

    return await asyncio.gather(*(one(c) for c in cases))


def main(argv: list[str] | None = None, provider: Any = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--live", action="store_true", help="call the real model (needs GCP creds)")
    p.add_argument("--require", action="store_true", help="fail instead of skipping")
    p.add_argument("--only", action="append", help="dataset name, repeatable")
    p.add_argument("--limit", type=int)
    p.add_argument("--intent-min", type=float, default=85.0)
    p.add_argument("--amount-min", type=float, default=90.0)
    p.add_argument("--report", default=str(scoring.EVALS / "reports" / "text_report.md"))
    args = p.parse_args(argv)

    live = args.live or os.environ.get("EVALS_LIVE") == "1"
    if not live and provider is None:
        print("SKIPPED text evals: they call the real LIVE_MODEL. Run `make evals-live` "
              "(needs GCP credentials) or pass --live.")  # fmt: skip
        return 1 if args.require else 0

    from sarathi.settings import Settings

    settings = Settings()
    if provider is None:
        from sarathi.voice.adk_live import GeminiLiveProvider

        provider = GeminiLiveProvider.from_settings(settings)
    cases = scoring.load_cases(set(args.only) if args.only else None)[: args.limit]
    contexts = scoring.load_contexts()
    results = asyncio.run(run_all(provider, cases, contexts))

    text = scoring.report(
        results, {c["id"]: c for c in cases}, settings.live_model, args.intent_min, args.amount_min
    )
    out = Path(args.report)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="utf-8")
    totals = scoring.tally(results)["ALL"]
    print(
        f"intent {totals.intent_pct:.0f}%  slots {totals.slot_pct:.0f}%  "
        f"amount {totals.amount_pct:.0f}%  ({totals.cases} scored, {totals.skipped} skipped)  "
        f"report: {out}"
    )
    if not totals.cases:
        print("No cases scored (all skipped or none selected); nothing was measured.")
        return 1 if args.require else 0
    return 0 if scoring.passes(totals, args.intent_min, args.amount_min) else 1


if __name__ == "__main__":
    sys.exit(main())
