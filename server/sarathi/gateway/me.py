"""POST /v1/me/bootstrap and /v1/me/sample-farm: account setup for a signed-in uid (HLD §16).

These routes run before the `farmer_id` claim exists, so they authenticate the uid, not the claim.
"""

import time
from collections import defaultdict, deque
from collections.abc import Awaitable, Callable
from datetime import datetime
from typing import Any

from fastapi import APIRouter, Header, HTTPException

from sarathi.admin.sample_farm import copy_sample_farm
from sarathi.gateway.auth import AuthError
from sarathi.store.backend import Backend

UidVerifier = Callable[[str], Awaitable[str]]
ClaimsSetter = Callable[[str, dict[str, Any]], None]
Wipe = Callable[[str], Awaitable[None]]

RATE_LIMIT = 10  # calls per uid per window, per route
RATE_WINDOW_S = 60.0


class RateLimiter:
    def __init__(self, limit: int = RATE_LIMIT, window_s: float = RATE_WINDOW_S) -> None:
        self._limit, self._window = limit, window_s
        self._hits: dict[str, deque[float]] = defaultdict(deque)

    def allow(self, key: str) -> bool:
        now = time.monotonic()
        hits = self._hits[key]
        while hits and now - hits[0] > self._window:
            hits.popleft()
        if len(hits) >= self._limit:
            return False
        hits.append(now)
        return True


def build_me_router(
    verify_uid: UidVerifier,
    set_claims: ClaimsSetter,
    backend: Backend,
    now: Callable[[], datetime],
    wipe: Wipe | None = None,
    limiter: RateLimiter | None = None,
) -> APIRouter:
    router = APIRouter(prefix="/v1/me")
    limiter = limiter or RateLimiter()

    async def uid_for(route: str, authorization: str | None) -> str:
        token = (authorization or "").removeprefix("Bearer ").strip()
        try:
            uid = await verify_uid(token)
        except AuthError:
            raise HTTPException(401, "unauthorized") from None
        if not limiter.allow(f"{route}:{uid}"):
            raise HTTPException(429, "too many requests")
        return uid

    @router.post("/bootstrap")
    async def bootstrap(authorization: str | None = Header(None)) -> dict[str, Any]:
        uid = await uid_for("bootstrap", authorization)
        is_new = await backend.get(f"farmers/{uid}") is None
        if is_new:
            await backend.set(
                f"farmers/{uid}",
                {"id": uid, "name": "", "locale": "hi", "onboarding_done": [], "created_at": now()},
            )
        set_claims(uid, {"farmer_id": uid})  # idempotent; the app force-refreshes its token
        return {"farmer_id": uid, "is_new": is_new}

    @router.post("/sample-farm")
    async def sample_farm(authorization: str | None = Header(None)) -> dict[str, Any]:
        uid = await uid_for("sample-farm", authorization)
        # Also serves "reset sample farm": the copy wipes then rewrites the account's own tree.
        count = await copy_sample_farm(backend, uid, now(), wipe=wipe)
        set_claims(uid, {"farmer_id": uid})
        return {"farmer_id": uid, "documents": count}

    return router
