"""In-memory Backend for unit tests; passes the same contract tests as the Firestore one."""

import asyncio
import copy
from collections.abc import Awaitable, Callable
from typing import Any

from sarathi.store.backend import Doc, T, Txn
from sarathi.store.service import Store


def _parent(path: str) -> str:
    return path.rsplit("/", 1)[0]


class MemoryBackend:
    def __init__(self) -> None:
        self._docs: dict[str, Doc] = {}
        self._lock = asyncio.Lock()  # one transaction at a time, as if Firestore had retried

    async def get(self, path: str) -> Doc | None:
        doc = self._docs.get(path)
        return copy.deepcopy(doc) if doc is not None else None

    async def set(self, path: str, data: Doc, merge: bool = False) -> None:
        base = self._docs.get(path, {}) if merge else {}
        self._docs[path] = {**base, **copy.deepcopy(data)}

    async def list(
        self,
        collection: str,
        *,
        where: dict[str, Any] | None = None,
        order_by: str | None = None,
        descending: bool = False,
        limit: int | None = None,
    ) -> list[Doc]:
        rows = [copy.deepcopy(d) for p, d in self._docs.items() if _parent(p) == collection]
        for key, value in (where or {}).items():
            rows = [r for r in rows if r.get(key) == value]
        if order_by:
            rows.sort(key=lambda r: r[order_by], reverse=descending)
        return rows[:limit] if limit else rows

    async def transaction(self, fn: Callable[[Txn], Awaitable[T]]) -> T:
        async with self._lock:
            txn = _MemoryTxn(self)
            result = await fn(txn)
            for path, data, merge in txn.writes:
                await self.set(path, data, merge)
            return result


class _MemoryTxn:
    def __init__(self, backend: MemoryBackend) -> None:
        self._b = backend
        self.writes: list[tuple[str, Doc, bool]] = []

    async def get(self, path: str) -> Doc | None:
        return await self._b.get(path)

    async def list(self, collection: str) -> list[Doc]:
        return await self._b.list(collection)

    def set(self, path: str, data: Doc, merge: bool = False) -> None:
        self.writes.append((path, data, merge))


def memory_store() -> Store:
    return Store(MemoryBackend())
