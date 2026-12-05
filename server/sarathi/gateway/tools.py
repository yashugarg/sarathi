"""Seam between the gateway and the coordinator (ticket 10).

The gateway owns the socket and the provider; the coordinator owns Tools, Cards, the confirm
gate and the prompt. They meet here: `ToolHost.open_session` gives one `ToolSession` per
connection, and the session pushes everything the app should see through a `Sink`.
"""

from typing import Any, Literal, Protocol

from sarathi.gateway.protocol import ImageAttached, UiAction
from sarathi.gateway.results import IST, AgentName, Card, ToolResult
from sarathi.voice import ToolSpec

__all__ = ["IST", "AgentName", "Card", "Sink", "ToolHost", "ToolResult", "ToolSession"]


class Sink(Protocol):
    """What the coordinator may push to the app and the model. Never raises on a gone socket."""

    async def card(self, card: Card) -> None: ...
    async def navigate(self, screen: str, params: dict[str, Any]) -> None: ...
    async def agent_status(self, agent: AgentName, state: Literal["working", "done"]) -> None: ...
    async def model_text(self, text: str) -> None: ...


class ToolSession(Protocol):
    system_instruction: str
    specs: tuple[ToolSpec, ...]

    async def start(self, sink: Sink) -> None:
        """After `session.ready`: re-send the Cards of the farmer's open Drafts."""
        ...

    async def run(self, name: str, args: dict[str, Any]) -> dict[str, Any]:
        """Run a Tool end to end (status, Card, deadlines); returns `for_model`. Never raises."""
        ...

    async def on_caption(
        self, role: Literal["farmer", "sarathi"], text: str, final: bool
    ) -> None: ...
    async def on_turn_complete(self) -> None: ...
    async def on_ui_action(self, msg: UiAction) -> None: ...
    async def on_ui_speak(self, card_id: str) -> None: ...
    async def on_image_attached(self, msg: ImageAttached) -> None: ...


class ToolHost(Protocol):
    async def open_session(
        self, *, farmer_id: str, session_id: str, locale: str, mode: str
    ) -> ToolSession: ...
