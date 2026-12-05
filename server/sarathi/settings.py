from functools import lru_cache
from typing import Literal

from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Env var names are the upper-cased field names; Cloud Run injects exactly these."""

    model_config = SettingsConfigDict(env_file=".env.local", extra="ignore")

    env: str = "local"
    gcp_project: str = "sarathi-516213"
    gcp_location: str = "us-central1"  # Gemini Live is served only from regional us-central1
    live_model: str = "gemini-3.8-live"
    live_voice: str = "Despina"
    live_hold_to_talk: bool = False  # True: automatic VAD off, app sends activity start/end
    voice_provider: Literal["gemini", "none"] = "gemini"
    store_backend: Literal["firestore", "memory"] = "firestore"
    google_genai_use_vertexai: bool = True  # FALSE: Gemini Developer API (synthetic data only)
    google_api_key: SecretStr | None = None  # AI Studio key; env or .env.local, never committed
    diag_model: str = "gemini-3.8-flash"
    diag_location: str = "global"  # gemini-3.8-flash: Vertex `global` only (404 in us-central1)
    tts_voice: str = "hi-IN-Chirp3-HD-Despina"
    mandi_source: Literal["live", "snapshot"] = "snapshot"
    demo_farmer_id: str = "demo_ramesh"
    admin_token: SecretStr | None = None
    datagov_api_key: SecretStr | None = None
    service_url: str | None = None  # OIDC audience for job endpoints


@lru_cache
def get_settings() -> Settings:
    return Settings()
