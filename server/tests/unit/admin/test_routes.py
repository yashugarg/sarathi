import asyncio

import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr

from sarathi.admin.routes import get_claims_setter, get_seed_target
from sarathi.main import create_app
from sarathi.settings import Settings, get_settings
from sarathi.store.memory import MemoryBackend


def await_(coro):
    return asyncio.run(coro)


@pytest.fixture
def ctx():
    app = create_app()
    backend, claims = MemoryBackend(), []
    app.dependency_overrides[get_settings] = lambda: Settings(
        admin_token=SecretStr("tok"), demo_farmer_id="demo_ramesh"
    )
    app.dependency_overrides[get_seed_target] = lambda: (backend, None)
    app.dependency_overrides[get_claims_setter] = lambda: lambda uid, c: claims.append((uid, c))
    return TestClient(app), backend, claims


H = {"X-Admin-Token": "tok"}


def test_reset_reloads_the_demo_farmer(ctx):
    client, backend, _ = ctx
    r = client.post("/admin/demo/reset", headers=H)
    assert r.status_code == 200
    ramu = await_(backend.get("farmers/demo_ramesh/parties/ramu"))
    assert ramu["balance_paise"] == 240_000
    assert r.json()["farmer_id"] == "demo_ramesh"


def test_bind_sets_the_farmer_id_claim(ctx):
    client, _, claims = ctx
    r = client.post("/admin/demo/bind", headers=H, json={"uid": "phone-uid-1"})
    assert r.status_code == 200
    assert claims == [("phone-uid-1", {"farmer_id": "demo_ramesh"})]


def test_admin_routes_reject_a_wrong_token(ctx):
    client, backend, claims = ctx
    bad = {"X-Admin-Token": "wrong"}
    assert client.post("/admin/demo/reset", headers=bad).status_code == 401
    assert client.post("/admin/demo/bind", headers=bad, json={"uid": "u"}).status_code == 401
    assert client.post("/admin/demo/reset").status_code == 401
    assert await_(backend.get("farmers/demo_ramesh")) is None and claims == []
