from functools import lru_cache
from typing import Literal

from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Env var names are the upper-cased field names; Cloud Run injects exactly these."""

    model_config = SettingsConfigDict(env_file=".env.local", extra="ignore")

    env: str = "local"
    gcp_project: str = "sarathi-516213"
    gcp_location: str = "us-central1"
    live_model: str = "gemini-3.8-live"
    live_voice: str = "Despina"
    diag_model: str = "gemini-3.8-flash"
    tts_voice: str = "hi-IN-Chirp3-HD-Despina"
    mandi_source: Literal["live", "snapshot"] = "snapshot"
    demo_farmer_id: str = "demo_ramesh"
    admin_token: SecretStr | None = None
    datagov_api_key: SecretStr | None = None
    service_url: str | None = None  # OIDC audience for job endpoints


@lru_cache
def get_settings() -> Settings:
    return Settings()
