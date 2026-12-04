import pytest
from fastapi.testclient import TestClient

from sarathi.main import create_app
from sarathi.settings import get_settings
from sarathi.store.firestore import lazy_firestore_store


@pytest.fixture
def firestore_no_creds(monkeypatch, tmp_path):
    monkeypatch.setenv("STORE_BACKEND", "firestore")
    monkeypatch.setenv("VOICE_PROVIDER", "gemini")
    monkeypatch.setenv("GOOGLE_APPLICATION_CREDENTIALS", str(tmp_path / "missing.json"))
    monkeypatch.delenv("FIRESTORE_EMULATOR_HOST", raising=False)
    get_settings.cache_clear()
    yield
    get_settings.cache_clear()


def test_app_and_health_work_without_credentials(firestore_no_creds):
    app = create_app()
    assert TestClient(app).get("/health").json() == {"status": "ok"}


async def test_store_use_without_credentials_fails_loud(firestore_no_creds):
    def no_client():
        raise OSError("no creds")

    store = lazy_firestore_store(no_client)
    with pytest.raises(RuntimeError, match="credentials"):
        await store._b.get("farmers/x")  # noqa: SLF001
