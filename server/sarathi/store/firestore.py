"""Firestore Backend (async client). Transactions live in store/ only (server/CLAUDE.md)."""

from collections.abc import Awaitable, Callable
from typing import Any

from google.cloud import firestore

from sarathi.store.backend import Doc, T, Txn
from sarathi.store.service import Store


class FirestoreBackend:
    def __init__(
        self,
        client: firestore.AsyncClient | None = None,
        *,
        factory: Callable[[], firestore.AsyncClient] | None = None,
    ) -> None:
        self._client = client
        self._factory = factory

    @property
    def _c(self) -> firestore.AsyncClient:
        # Lazy so importing the app (and /health) works without credentials.
        if self._client is None:
            try:
                self._client = self._factory() if self._factory else None
            except Exception as exc:
                raise RuntimeError(
                    "Firestore client unavailable: set up credentials "
                    "(gcloud auth application-default login) or FIRESTORE_EMULATOR_HOST"
                ) from exc
            if self._client is None:
                raise RuntimeError("FirestoreBackend has no client")
        return self._client

    async def get(self, path: str) -> Doc | None:
        snap = await self._c.document(path).get()
        return snap.to_dict() if snap.exists else None

    async def set(self, path: str, data: Doc, merge: bool = False) -> None:
        await self._c.document(path).set(data, merge=merge)

    async def list(
        self,
        collection: str,
        *,
        where: dict[str, Any] | None = None,
        order_by: str | None = None,
        descending: bool = False,
        limit: int | None = None,
    ) -> list[Doc]:
        q: Any = self._c.collection(collection)
        for key, value in (where or {}).items():
            q = q.where(filter=firestore.FieldFilter(key, "==", value))
        if order_by:
            direction = firestore.Query.DESCENDING if descending else firestore.Query.ASCENDING
            q = q.order_by(order_by, direction=direction)
        if limit:
            q = q.limit(limit)
        return [s.to_dict() async for s in q.stream()]

    async def transaction(self, fn: Callable[[Txn], Awaitable[T]]) -> T:
        @firestore.async_transactional
        async def run(tx: firestore.AsyncTransaction) -> T:
            return await fn(_FirestoreTxn(self._c, tx))

        return await run(self._c.transaction())


class _FirestoreTxn:
    def __init__(self, client: firestore.AsyncClient, tx: firestore.AsyncTransaction) -> None:
        self._c = client
        self._tx = tx

    async def get(self, path: str) -> Doc | None:
        snap = await self._c.document(path).get(transaction=self._tx)
        return snap.to_dict() if snap.exists else None

    async def list(self, collection: str) -> list[Doc]:
        stream = self._c.collection(collection).stream(transaction=self._tx)
        return [s.to_dict() async for s in stream]

    def set(self, path: str, data: Doc, merge: bool = False) -> None:
        self._tx.set(self._c.document(path), data, merge=merge)


def firestore_store(client: firestore.AsyncClient) -> Store:
    return Store(FirestoreBackend(client))


def lazy_firestore_store(factory: Callable[[], firestore.AsyncClient]) -> Store:
    return Store(FirestoreBackend(factory=factory))
