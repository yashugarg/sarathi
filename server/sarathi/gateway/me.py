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

# token -> (uid, existing farmer_id claim or None)
IdentityVerifier = Callable[[str], Awaitable[tuple[str, str | None]]]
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
    verify_identity: IdentityVerifier,
    set_claims: ClaimsSetter,
    backend: Backend,
    now: Callable[[], datetime],
    wipe: Wipe | None = None,
    limiter: RateLimiter | None = None,
) -> APIRouter:
    router = APIRouter(prefix="/v1/me")
    limiter = limiter or RateLimiter()

    async def identity_for(route: str, authorization: str | None) -> tuple[str, str | None]:
        token = (authorization or "").removeprefix("Bearer ").strip()
        try:
            uid, claim = await verify_identity(token)
        except AuthError:
            raise HTTPException(401, "unauthorized") from None
        if not limiter.allow(f"{route}:{uid}"):
            raise HTTPException(429, "too many requests")
        return uid, claim

    @router.post("/bootstrap")
    async def bootstrap(authorization: str | None = Header(None)) -> dict[str, Any]:
        uid, claim = await identity_for("bootstrap", authorization)
        if claim:  # already bound (maybe to demo_ramesh by /admin/demo/bind): never rebind
            return {"farmer_id": claim, "is_new": False}
        is_new = await backend.get(f"farmers/{uid}") is None
        if is_new:
            await backend.set(
                f"farmers/{uid}",
                {"id": uid, "name": "", "locale": "hi", "onboarding_done": [], "created_at": now()},
            )
        set_claims(uid, {"farmer_id": uid})  # the app force-refreshes its token
        return {"farmer_id": uid, "is_new": is_new}

    @router.post("/sample-farm")
    async def sample_farm(authorization: str | None = Header(None)) -> dict[str, Any]:
        uid, claim = await identity_for("sample-farm", authorization)
        if claim and claim != uid:
            raise HTTPException(409, "account is bound to another farmer")
        if not await _may_overwrite(backend, uid):
            raise HTTPException(409, "farm already has data")
        # Also serves "reset sample farm": the copy wipes then rewrites the account's own tree.
        count = await copy_sample_farm(backend, uid, now(), wipe=wipe)
        if not claim:
            set_claims(uid, {"farmer_id": uid})
        return {"farmer_id": uid, "documents": count}

    return router


async def _may_overwrite(backend: Backend, uid: str) -> bool:
    """Only a missing, blank (just bootstrapped) or sample farm may be replaced by the copy."""
    farmer = await backend.get(f"farmers/{uid}")
    if farmer is None or farmer.get("sample"):
        return True
    blank = not farmer.get("name") and not farmer.get("onboarding_done")
    return blank and not await backend.list(f"farmers/{uid}/entries", limit=1)
