from fastapi import FastAPI

from sarathi.admin.routes import router as admin_router
from sarathi.agents.hisaab.routes import build_router as hisaab_routes
from sarathi.coordinator.coordinator import Coordinator
from sarathi.gateway.live import LiveDeps, build_live_router
from sarathi.integrations.fcm import FcmPush
from sarathi.integrations.firebase_auth import FirebaseTokenVerifier
from sarathi.integrations.storage import CloudAudioStore
from sarathi.integrations.tts import CloudTts
from sarathi.jobs.briefing import BriefingDeps, build_briefing_router
from sarathi.jobs.mandi_ingest import router as mandi_jobs_router
from sarathi.logging import configure_logging
from sarathi.settings import get_settings
from sarathi.store.memory import memory_store


def create_app(live: LiveDeps | None = None, briefing: BriefingDeps | None = None) -> FastAPI:
    configure_logging()
    settings = get_settings()
    app = FastAPI(title="sarathi-api")
    app.include_router(admin_router)
    app.include_router(mandi_jobs_router)

    # Not /healthz: Cloud Run reserves paths ending in "z".
    @app.get("/health")
    async def health() -> dict[str, str]:
        return {"status": "ok"}

    verifier = FirebaseTokenVerifier(settings.gcp_project)
    coordinator = Coordinator(memory_store())  # 09b swaps in the Firestore store with the provider
    # provider=None until the ADK adapter lands (09b): sessions get a recoverable error.
    live = live or LiveDeps(verifier=verifier, provider=None, tools=coordinator)
    app.include_router(build_live_router(live))
    if (store := getattr(live.tools, "store", None)) is not None:
        app.include_router(hisaab_routes(live.verifier, store, live.now))  # REST taps (ticket 13)

    briefing = briefing or BriefingDeps(
        store=coordinator.store,
        agents=lambda: coordinator.registry.agents,
        tts=CloudTts(),
        audio=CloudAudioStore(f"{settings.gcp_project}-media"),
        push=FcmPush(),
        verifier=verifier,
    )
    app.include_router(build_briefing_router(briefing))

    return app


app = create_app()
