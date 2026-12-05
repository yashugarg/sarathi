from fastapi import FastAPI
from google.cloud import firestore

from sarathi.admin.routes import get_claims_setter
from sarathi.admin.routes import router as admin_router
from sarathi.admin.seed import firestore_wipe
from sarathi.agents.hisaab.routes import build_router as hisaab_routes
from sarathi.coordinator.coordinator import Coordinator
from sarathi.gateway.live import LiveDeps, build_live_router
from sarathi.gateway.me import build_me_router
from sarathi.integrations.fcm import FcmPush
from sarathi.integrations.firebase_auth import FirebaseTokenVerifier
from sarathi.integrations.storage import CloudAudioStore
from sarathi.integrations.tts import CloudTts
from sarathi.jobs.briefing import BriefingDeps, build_briefing_router
from sarathi.jobs.mandi_ingest import router as mandi_jobs_router
from sarathi.logging import configure_logging
from sarathi.settings import get_settings
from sarathi.store.firestore import lazy_firestore_store
from sarathi.store.memory import memory_store
from sarathi.voice.adk_live import GeminiLiveProvider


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
    # AsyncClient honours FIRESTORE_EMULATOR_HOST locally
    store = (
        memory_store()
        if settings.store_backend == "memory"
        else lazy_firestore_store(lambda: firestore.AsyncClient(project=settings.gcp_project))
    )
    coordinator = Coordinator(store)
    # VOICE_PROVIDER=none: sessions get a recoverable error
    provider = (
        GeminiLiveProvider.from_settings(settings) if settings.voice_provider == "gemini" else None
    )
    live = live or LiveDeps(verifier=verifier, provider=provider, tools=coordinator)
    app.include_router(build_live_router(live))
    if (store := getattr(live.tools, "store", None)) is not None:
        app.include_router(hisaab_routes(live.verifier, store, live.now))  # REST taps (ticket 13)

    async def wipe(root: str) -> None:  # client built lazily so startup needs no credentials
        await firestore_wipe(firestore.AsyncClient(project=settings.gcp_project))(root)

    app.include_router(
        build_me_router(
            verifier.verify_identity,
            lambda uid, claims: get_claims_setter()(uid, claims),
            coordinator.store.backend,
            live.now,
            None if settings.store_backend == "memory" else wipe,
        )
    )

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
