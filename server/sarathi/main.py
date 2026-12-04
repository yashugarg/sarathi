from fastapi import FastAPI

<<<<<<< HEAD
from sarathi.admin.routes import router as admin_router
=======
from sarathi.coordinator.coordinator import Coordinator
>>>>>>> dff699f (10: coordinator, tool registry and confirm gate (V-3, V-5, V-7, R-7, X-1, X-2))
from sarathi.gateway.live import LiveDeps, build_live_router
from sarathi.integrations.firebase_auth import FirebaseTokenVerifier
from sarathi.logging import configure_logging
from sarathi.settings import get_settings
from sarathi.store.memory import memory_store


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
        verifier=FirebaseTokenVerifier(get_settings().gcp_project),
        provider=None,
        tools=Coordinator(memory_store()),  # 09b swaps in the Firestore store with the provider
    )
    app.include_router(build_live_router(live))

    return app


app = create_app()
