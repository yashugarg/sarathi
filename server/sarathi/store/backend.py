"""The tiny document-store seam under `Store`: Firestore in prod, a dict in unit tests."""

from collections.abc import Awaitable, Callable
from typing import Any, Protocol, TypeVar

T = TypeVar("T")
Doc = dict[str, Any]


class Txn(Protocol):
    """Reads happen before writes; writes apply when the transaction commits."""

    async def get(self, path: str) -> Doc | None: ...
    async def list(self, collection: str) -> list[Doc]: ...
    def set(self, path: str, data: Doc, merge: bool = False) -> None: ...


class Backend(Protocol):
    async def get(self, path: str) -> Doc | None: ...
    async def set(self, path: str, data: Doc, merge: bool = False) -> None: ...
    async def list(
        self,
        collection: str,
        *,
        where: dict[str, Any] | None = None,
        order_by: str | None = None,
        descending: bool = False,
        limit: int | None = None,
    ) -> list[Doc]: ...
    async def transaction(self, fn: Callable[[Txn], Awaitable[T]]) -> T: ...
