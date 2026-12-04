"""FCM pushes to the topic `farmer_{id}` (HLD §13). Only this module talks to FCM."""

import asyncio
from dataclasses import dataclass, field
from typing import Protocol


def topic(farmer_id: str) -> str:
    return f"farmer_{farmer_id}"


class Push(Protocol):
    async def notify(self, farmer_id: str, title: str, body: str, data: dict[str, str]) -> None:
        """A visible notification."""
        ...

    async def data(self, farmer_id: str, data: dict[str, str]) -> None:
        """A data-only message, e.g. `prices_updated` for widgets after a mandi ingest."""
        ...


class FcmPush:
    async def notify(self, farmer_id: str, title: str, body: str, data: dict[str, str]) -> None:
        from firebase_admin import messaging

        await self._send(
            messaging.Message(
                topic=topic(farmer_id),
                notification=messaging.Notification(title=title, body=body),
                data=data,
            )
        )

    async def data(self, farmer_id: str, data: dict[str, str]) -> None:
        from firebase_admin import messaging

        await self._send(messaging.Message(topic=topic(farmer_id), data=data))

    async def _send(self, message: object) -> None:
        import firebase_admin
        from firebase_admin import messaging

        if not firebase_admin._apps:
            firebase_admin.initialize_app()
        await asyncio.to_thread(messaging.send, message)


@dataclass
class FakePush:
    notifications: list[tuple[str, str, str, dict[str, str]]] = field(default_factory=list)
    data_messages: list[tuple[str, dict[str, str]]] = field(default_factory=list)

    async def notify(self, farmer_id: str, title: str, body: str, data: dict[str, str]) -> None:
        self.notifications.append((farmer_id, title, body, data))

    async def data(self, farmer_id: str, data: dict[str, str]) -> None:
        self.data_messages.append((farmer_id, data))
