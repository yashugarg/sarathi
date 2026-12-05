"""The morning Briefing: Roundup facts -> template text -> TTS MP3 -> Storage + Firestore + push.

Routes (HLD §7.5, §13): `POST /internal/jobs/briefing` (Cloud Scheduler), `POST
/admin/briefing/run` (on-stage), `POST /v1/briefings/today` (the app: get or generate).
"""

import logging
from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime
from typing import Annotated, Any

from fastapi import APIRouter, Depends, Header, HTTPException

from sarathi.admin.auth import require_admin, require_scheduler
from sarathi.coordinator.registry import Agent
from sarathi.coordinator.roundup import SOURCE, build_roundup
from sarathi.gateway.auth import AuthError, TokenVerifier
from sarathi.gateway.results import IST
from sarathi.i18n import load_templates
from sarathi.integrations.fcm import Push
from sarathi.integrations.storage import AudioStore
from sarathi.integrations.tts import VOICES, Tts
from sarathi.settings import Settings, get_settings
from sarathi.store.models import Briefing, Farmer, FeedItem
from sarathi.store.service import Store

log = logging.getLogger(__name__)

WINDOW_MIN = 10  # the job runs at 05:55 for farmers whose briefing_time is 06:00 (HLD §13)


@dataclass
class BriefingDeps:
    store: Store
    agents: Callable[[], list[Agent]]
    tts: Tts
    audio: AudioStore
    push: Push
    verifier: TokenVerifier
    now: Callable[[], datetime] = lambda: datetime.now(IST)


def _locale(farmer: Farmer) -> str:
    return farmer.locale if farmer.locale in VOICES else "hi"


def audio_path(farmer_id: str, day: str) -> str:
    return f"briefings/{farmer_id}/{day}.mp3"


async def generate_briefing(deps: BriefingDeps, farmer: Farmer, *, push: bool = True) -> Briefing:
    now = deps.now()
    locale = _locale(farmer)
    roundup = await build_roundup(deps.store, farmer, now, deps.agents(), locale)
    speak = roundup.speak(greeting=True)
    day = now.date().isoformat()
    path: str | None = audio_path(farmer.id, day)
    try:
        await deps.audio.put(path, await deps.tts.synthesize(speak, locale))
    except Exception:  # NF-8: the farmer still gets the text; the app plays no audio
        log.exception("briefing audio failed", extra={"farmer": farmer.id, "date": day})
        path = None
    briefing = Briefing(
        date=now.date(),
        facts=roundup.share(),
        locale=locale,
        text=speak,
        audio_path=path,
        generated_at=now,
    )
    await deps.store.put_briefing(farmer.id, briefing)
    await deps.store.add_feed_item(
        farmer.id,
        FeedItem(
            id=f"briefing-{day}",
            agent="sarathi",
            kind="briefing",
            params={"date": day},
            card_type="briefing",
            ts=now,
        ),
    )
    if push:
        t = load_templates(locale, "notify")
        await deps.push.notify(
            farmer.id,
            t["briefing_title"],
            t["briefing_body"],
            {"briefing_date": day},
        )
    return briefing


def briefing_card(b: Briefing) -> dict[str, Any]:
    """`briefing` Card payload (protocol/cards.schema.json)."""
    return {
        "speak": b.text,
        "as_of": b.generated_at.astimezone(IST).isoformat(timespec="seconds"),  # store reads UTC
        "source": SOURCE,
        "briefing_id": b.date.isoformat(),
        "date": b.date.isoformat(),
        **b.facts,
    }


def _minutes(hhmm: str) -> int:
    h, m = hhmm.split(":")
    return int(h) * 60 + int(m)


async def run_due_briefings(deps: BriefingDeps) -> list[str]:
    """Farmers whose briefing_time is within the window and who have none today yet."""
    now = deps.now()
    nowm = now.hour * 60 + now.minute
    done: list[str] = []
    for farmer in await deps.store.list_farmers():
        if abs(_minutes(farmer.briefing_time) - nowm) > WINDOW_MIN:
            continue
        if await deps.store.get_briefing(farmer.id, now.date().isoformat()) is not None:
            continue  # a scheduler retry must not notify twice
        try:
            await generate_briefing(deps, farmer)
            done.append(farmer.id)
        except Exception:  # one farmer's failure must not block the rest
            log.exception("briefing failed", extra={"farmer": farmer.id})
    return done


def build_briefing_router(deps: BriefingDeps) -> APIRouter:
    router = APIRouter()

    async def farmer_or_404(farmer_id: str) -> Farmer:
        farmer = await deps.store.get_farmer(farmer_id)
        if farmer is None:
            raise HTTPException(404, "farmer not found")
        return farmer

    @router.post("/internal/jobs/briefing", dependencies=[Depends(require_scheduler)])
    async def job() -> dict[str, list[str]]:
        return {"farmers": await run_due_briefings(deps)}

    @router.post("/admin/briefing/run", dependencies=[Depends(require_admin)])
    async def admin_run(
        settings: Annotated[Settings, Depends(get_settings)],
        farmer: str | None = None,
        push: bool = False,
    ) -> dict[str, Any]:
        f = await farmer_or_404(farmer or settings.demo_farmer_id)
        b = await generate_briefing(deps, f, push=push)
        return {"farmer_id": f.id, "audio_path": b.audio_path, "card": briefing_card(b)}

    @router.post("/v1/briefings/today")
    async def today(authorization: Annotated[str | None, Header()] = None) -> dict[str, Any]:
        if not authorization or not authorization.lower().startswith("bearer "):
            raise HTTPException(401, "unauthorized")
        try:
            farmer_id = await deps.verifier.verify(authorization[7:])
        except AuthError:
            raise HTTPException(401, "unauthorized") from None
        f = await farmer_or_404(farmer_id)
        b = await deps.store.get_briefing(f.id, deps.now().date().isoformat())
        if b is None:
            b = await generate_briefing(deps, f, push=False)  # on-demand: the app is open already
        return {"audio_path": b.audio_path, "card": briefing_card(b)}

    return router
