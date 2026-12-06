"""Tool registry: what Agents register and how a call is validated, timed and answered.

An Agent is a package exposing `AGENT = Agent(...)`; adding one is a new package plus one line
in `coordinator/agents.py`. Each `ToolDef` is one line in the Agent's `tools.py`.
"""

import asyncio
import logging
import time
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from datetime import date, datetime
from pathlib import Path
from typing import TYPE_CHECKING, Any, Literal

from pydantic import BaseModel, ValidationError

from sarathi.coordinator.summary import SummaryProvider
from sarathi.gateway.results import AgentName, Card, ToolResult
from sarathi.gateway.strings import text
from sarathi.store.models import Draft
from sarathi.store.service import Store

if TYPE_CHECKING:
    from sarathi.coordinator.gate import ConfirmGate

log = logging.getLogger(__name__)

Kind = Literal["read", "write", "diagnosis"]
Late = Callable[[ToolResult], Awaitable[None]]


@dataclass(frozen=True)
class Deadlines:
    """HLD §7.4. Reads are cancelled; a write keeps running and is reported as still saving."""

    read: float = 3.0
    write: float = 8.0
    diagnosis: float = 15.0


@dataclass
class ToolContext:
    """Injected into every handler; `gate` is the reusable confirm check Hisaab calls."""

    farmer_id: str
    session_id: str
    locale: str
    now: datetime
    store: Store
    gate: "ConfirmGate"
    photos: dict[str, str] = field(default_factory=dict)  # photo_id -> Storage path (crop doctor)
    # photo_id -> running diagnosis, shared by a session's contexts so a duplicate call awaits it
    inflight: dict[str, asyncio.Future[Any]] = field(default_factory=dict)

    @property
    def today(self) -> date:
        return self.now.date()


Handler = Callable[[ToolContext, Any], Awaitable[ToolResult]]
ActionHandler = Callable[[ToolContext, dict[str, Any], Any], Awaitable[ToolResult]]


@dataclass(frozen=True)
class ToolDef:
    name: str
    description: str
    args: type[BaseModel]
    handler: Handler
    kind: Kind = "read"


@dataclass(frozen=True)
class ActionDef:
    """Tap path: `ui.action` on a Card of `card_type` runs `handler(ctx, card_payload, msg)`.

    Kept apart from model Tools so the model can never reach the tap-only (no read-back) path.
    """

    card_type: str
    action: str
    handler: ActionHandler
    kind: Kind = "write"


@dataclass(frozen=True)
class Agent:
    name: AgentName
    package: Path  # holds prompt.<locale>.md
    tools: tuple[ToolDef, ...] = ()
    actions: tuple[ActionDef, ...] = ()
    # Rebuilds the Card of an open Draft after a reconnect (HLD §7.2 step 2.3).
    draft_card: Callable[[ToolContext, Draft], Card | None] | None = None
    # This Agent's facts for the Roundup and the Briefing (coordinator/summary.py).
    summary_today: SummaryProvider | None = None

    def prompt(self, locale: str, mode: str = "talk") -> str:
        """`prompt.<locale>.md`, plus `prompt.<mode>.<locale>.md` when the Session mode has one."""
        parts = []
        for stem in ("prompt", f"prompt.{mode}") if mode != "talk" else ("prompt",):
            for loc in (locale, "hi"):
                path = self.package / f"{stem}.{loc}.md"
                if path.exists():
                    parts.append(path.read_text(encoding="utf-8").strip())
                    break
        return "\n\n".join(parts)


class ToolRegistry:
    def __init__(self, agents: list[Agent], deadlines: Deadlines = Deadlines()):
        self.agents = agents
        self.deadlines = deadlines
        self._tools: dict[str, tuple[Agent, ToolDef]] = {}
        self._actions: dict[tuple[str, str], tuple[Agent, ActionDef]] = {}
        for agent in agents:
            for tool in agent.tools:
                if tool.name in self._tools:
                    raise ValueError(f"duplicate tool {tool.name}")
                self._tools[tool.name] = (agent, tool)
            for action in agent.actions:
                self._actions[(action.card_type, action.action)] = (agent, action)

    def schemas(self) -> list[tuple[str, str, dict[str, Any]]]:
        return [
            (t.name, t.description, t.args.model_json_schema()) for _, t in self._tools.values()
        ]

    def agent_of(self, name: str) -> AgentName:
        found = self._tools.get(name)
        return found[0].name if found else "sarathi"

    def action_agent(self, card_type: str, action: str) -> AgentName | None:
        found = self._actions.get((card_type, action))
        return found[0].name if found else None

    async def call(
        self, ctx: ToolContext, name: str, args: dict[str, Any], late: Late
    ) -> ToolResult:
        """Validate, run under the Tool's deadline, and never raise (X-2, NF-8)."""
        found = self._tools.get(name)
        if found is None:
            return _error("unknown_tool", ctx.locale)
        tool = found[1]
        try:
            parsed = tool.args.model_validate(args)
        except ValidationError as e:
            fields = sorted({str(err["loc"][0]) for err in e.errors() if err["loc"]})
            return _error("invalid_args", ctx.locale, fields=fields)
        return await self._run(name, tool.kind, lambda: tool.handler(ctx, parsed), ctx, late)

    async def tap(
        self,
        ctx: ToolContext,
        card_type: str,
        action: str,
        payload: dict[str, Any],
        msg: Any,
        late: Late,
    ) -> ToolResult | None:
        found = self._actions.get((card_type, action))
        if found is None:
            return None
        act = found[1]
        return await self._run(
            f"{card_type}.{action}", act.kind, lambda: act.handler(ctx, payload, msg), ctx, late
        )

    async def _run(
        self,
        name: str,
        kind: Kind,
        start: Callable[[], Awaitable[ToolResult]],
        ctx: ToolContext,
        late: Late,
    ) -> ToolResult:
        started = time.monotonic()
        task = asyncio.ensure_future(start())
        deadline = getattr(self.deadlines, kind)
        try:
            if kind == "write":
                # shield: a write caught by the deadline is not cancelled mid-transaction
                return await asyncio.wait_for(asyncio.shield(task), deadline)
            return await asyncio.wait_for(task, deadline)
        except TimeoutError:
            log.warning("tool timeout", extra={"session_id": ctx.session_id, "tool": name})
            if kind != "write":
                return _error("timeout", ctx.locale)
            task.add_done_callback(lambda t: asyncio.ensure_future(_deliver_late(t, name, late)))
            return ToolResult({"status": "saving", "speak": text("still_saving", ctx.locale)})
        except Exception:
            log.exception("tool failed", extra={"session_id": ctx.session_id, "tool": name})
            return _error("tool_failed", ctx.locale)
        finally:
            log.info(
                "tool done",
                extra={
                    "session_id": ctx.session_id,
                    "tool": name,
                    "latency_ms": int((time.monotonic() - started) * 1000),
                },
            )


async def _deliver_late(task: "asyncio.Future[ToolResult]", name: str, late: Late) -> None:
    if task.cancelled() or task.exception() is not None:
        log.error("late write failed", extra={"tool": name}, exc_info=task.exception())
        return
    await late(task.result())


def _error(code: str, locale: str, **extra: Any) -> ToolResult:
    key = "tool_error" if code == "tool_failed" else code
    return ToolResult({"error": code, "speak": text(key, locale), **extra})
