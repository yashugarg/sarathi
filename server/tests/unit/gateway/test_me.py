from datetime import datetime, timedelta, timezone

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from sarathi.gateway.auth import AuthError
from sarathi.gateway.me import RateLimiter, build_me_router
from sarathi.store.memory import MemoryBackend

IST = timezone(timedelta(hours=5, minutes=30))
NOW = datetime(2026, 12, 5, 9, 0, tzinfo=IST)


async def _verify(token: str) -> str:
    if not token.startswith("tok-"):
        raise AuthError("bad")
    return token.removeprefix("tok-")


@pytest.fixture
def ctx():
    backend, claims = MemoryBackend(), []
    app = FastAPI()
    app.include_router(
        build_me_router(_verify, lambda u, c: claims.append((u, c)), backend, lambda: NOW)
    )
    return TestClient(app), backend, claims


def auth(uid):
    return {"Authorization": f"Bearer tok-{uid}"}


def test_bootstrap_creates_farmer_and_sets_claim(ctx):
    client, _, claims = ctx
    r = client.post("/v1/me/bootstrap", headers=auth("u1"))
    assert r.json() == {"farmer_id": "u1", "is_new": True}
    assert claims == [("u1", {"farmer_id": "u1"})]


def test_bootstrap_is_idempotent(ctx):
    client, _, claims = ctx
    client.post("/v1/me/bootstrap", headers=auth("u1"))
    r = client.post("/v1/me/bootstrap", headers=auth("u1"))
    assert r.json() == {"farmer_id": "u1", "is_new": False}
    assert claims[0] == claims[1]


def test_rejects_bad_token(ctx):
    client, _, claims = ctx
    assert client.post("/v1/me/bootstrap", headers={"Authorization": "Bearer x"}).status_code == 401
    assert client.post("/v1/me/sample-farm").status_code == 401
    assert claims == []


async def test_sample_farms_are_isolated_and_skip_onboarding(ctx):
    client, backend, _ = ctx
    client.post("/v1/me/bootstrap", headers=auth("a"))
    assert client.post("/v1/me/sample-farm", headers=auth("a")).status_code == 200
    client.post("/v1/me/sample-farm", headers=auth("b"))
    await backend.set("farmers/a/parties/ramu", {"balance_paise": 1}, merge=True)
    assert (await backend.get("farmers/b/parties/ramu"))["balance_paise"] == 240_000
    assert await backend.get("farmers/demo_ramesh") is None
    farmer = await backend.get("farmers/a")
    assert farmer["id"] == "a" and farmer["consent"]["version"] == "2026-12"
    assert "mandis" in farmer["onboarding_done"] and "consent" not in farmer["onboarding_done"]


def test_rate_limited_per_uid():
    app = FastAPI()
    app.include_router(
        build_me_router(
            _verify, lambda u, c: None, MemoryBackend(), lambda: NOW, limiter=RateLimiter(2, 60)
        )
    )
    client = TestClient(app)
    codes = [client.post("/v1/me/bootstrap", headers=auth("u")).status_code for _ in range(3)]
    assert codes == [200, 200, 429]
    assert client.post("/v1/me/bootstrap", headers=auth("v")).status_code == 200
