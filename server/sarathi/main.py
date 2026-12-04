from fastapi import FastAPI

from sarathi.admin.routes import router as admin_router
from sarathi.gateway.live import LiveDeps, build_live_router
from sarathi.integrations.firebase_auth import FirebaseTokenVerifier
from sarathi.logging import configure_logging
from sarathi.settings import get_settings


def create_app(live: LiveDeps | None = None) -> FastAPI:
    configure_logging()
    app = FastAPI(title="sarathi-api")
    app.include_router(admin_router)

    # Not /healthz: Cloud Run reserves paths ending in "z".
    @app.get("/health")
    async def health() -> dict[str, str]:
        return {"status": "ok"}

    # provider=None until the ADK adapter lands (09b): sessions get a recoverable error.
    live = live or LiveDeps(
        verifier=FirebaseTokenVerifier(get_settings().gcp_project), provider=None
    )
    app.include_router(build_live_router(live))

    return app


app = create_app()
