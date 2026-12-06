"""Crop doctor Tools (HLD §12). The model picks Problem ids; the Crop KB supplies every Remedy."""

import asyncio
import logging
import time
import uuid
from collections.abc import Callable
from datetime import timedelta
from typing import Any

from pydantic import BaseModel, Field

from sarathi.agents.crop_doctor import cards
from sarathi.agents.crop_doctor.kb import Problem, crop_from_text, kb_crops, load_kb, problems_text
from sarathi.coordinator.registry import ToolContext, ToolDef
from sarathi.coordinator.summary import AgentSummary, SummaryContext
from sarathi.domain.briefing import FollowUp as BriefingFollowUp
from sarathi.gateway.results import Card, ToolResult
from sarathi.integrations.diag_model import DiagModel, DiagRequest, RawCandidate
from sarathi.integrations.photos import PhotoStore
from sarathi.store.models import Diagnosis, FeedItem, FollowUp, Plot

log = logging.getLogger(__name__)

DIAG_BUDGET_S = 12.0  # all model calls of one diagnosis; the Tool deadline is 15 s (HLD §7.4)
FOLLOW_UP_DAYS = 3  # PRD §8 journey 5
_RANK = {"high": 0, "medium": 1, "low": 2}


class DiagnoseArgs(BaseModel):
    photo_id: str
    crop: str = Field(description="Crop id: soybean or wheat.")
    plot: str | None = Field(None, description="Plot id or name, if the farmer said which plot.")
    stage_days: int | None = Field(None, description="Days since sowing.")
    days_since_spray: int | None = None
    affected_share: str | None = Field(None, description="How much of the field is affected.")
    farmer_words: str = ""


class EscalateArgs(BaseModel):
    reason: str = Field("farmer_asked", description="Why the farmer needs an expert.")


def _t(ctx: ToolContext) -> dict[str, Any]:
    return cards.t(ctx.locale)


def _answers(args: DiagnoseArgs) -> dict[str, str | int | float]:
    given = {
        "crop_age_days": args.stage_days,
        "days_since_last_spray": args.days_since_spray,
        "affected_share": args.affected_share,
    }
    return {k: v for k, v in given.items() if v is not None}


def validate(raw: list[RawCandidate], kb: dict[str, Problem]) -> list[tuple[RawCandidate, Problem]]:
    """Top 3 known Problems, best first. An id not in the KB is dropped (C-4)."""
    seen: set[str] = set()
    kept = []
    for c in sorted(raw, key=lambda c: _RANK[c.confidence]):  # stable: model order breaks ties
        if c.problem_id in kb and c.problem_id not in seen:
            seen.add(c.problem_id)
            kept.append((c, kb[c.problem_id]))
    return kept[:3]


def _matched(c: RawCandidate, p: Problem) -> list[str]:
    return [f"symptom_{n}" for n in dict.fromkeys(c.matched_symptoms) if 1 <= n <= len(p.symptoms)]


def _find_plot(plots: list[Plot], ref: str | None) -> Plot | None:
    if not ref:
        return None
    ref = ref.strip().casefold()
    return next((p for p in plots if ref in (p.id.casefold(), p.name.casefold())), None)


def _photo_mime(path: str) -> str:
    return "image/png" if path.lower().endswith(".png") else "image/jpeg"


def _escalation(ctx: ToolContext, reason: str, key: str, extra: dict[str, Any]) -> ToolResult:
    speak = _t(ctx)[key]
    card = Card("escalate", cards.escalate_card(ctx.now, reason, speak))
    return ToolResult({"speak": speak, "escalate": True, "reason": reason, **extra}, card)


def build_tools(diag: Callable[[], DiagModel], photos: Callable[[], PhotoStore]):
    async def diagnose_crop(ctx: ToolContext, args: DiagnoseArgs) -> ToolResult:
        """One diagnosis per photo: a call during a running one waits for it and adds no cards."""
        running = ctx.inflight.get(args.photo_id)
        if running is not None:
            shared = await asyncio.shield(running)
            return ToolResult(shared.for_model)  # the first caller delivers the cards
        done: asyncio.Future[ToolResult] = asyncio.get_running_loop().create_future()
        done.add_done_callback(lambda f: f.cancelled() or f.exception())  # joiners may be gone
        ctx.inflight[args.photo_id] = done
        try:
            result = await _diagnose(ctx, args)
        except BaseException:
            done.set_exception(RuntimeError("diagnosis did not finish"))
            raise
        else:
            done.set_result(result)
            return result
        finally:
            ctx.inflight.pop(args.photo_id, None)

    async def _diagnose(ctx: ToolContext, args: DiagnoseArgs) -> ToolResult:
        named = crop_from_text(args.farmer_words)  # the farmer's words beat the model's guess
        first = named or crop_from_text(args.crop) or args.crop
        if not load_kb(first):
            return _escalation(ctx, "unsupported_crop", "escalate_unsupported", {})
        path = ctx.photos.get(args.photo_id)
        if path is None:
            return ToolResult({"error": "no_photo", "speak": _t(ctx)["no_photo"]})
        image = await photos().get(path)
        deadline = time.monotonic() + DIAG_BUDGET_S

        async def run(crop: str):
            result = await asyncio.wait_for(
                diag().diagnose(
                    DiagRequest(
                        image=image,
                        mime=_photo_mime(path),
                        crop=crop,
                        problems_text=problems_text(crop),
                        farmer_words=args.farmer_words,
                        answers=_answers(args),
                    )
                ),
                max(deadline - time.monotonic(), 0.01),
            )
            return result, validate(result.candidates, load_kb(crop))

        crop_id = first
        result, ranked = await run(first)
        if not ranked:
            # Nothing fits this crop: try the other crops once each, in parallel, inside the
            # budget. A crop the farmer named needs a high-confidence match to be overruled.
            others = [c for c in kb_crops() if c != first]
            tries = await asyncio.gather(*(run(c) for c in others), return_exceptions=True)
            floor = {"high"} if named else {"high", "medium"}
            for other, tried in zip(others, tries, strict=True):
                if isinstance(tried, BaseException):
                    log.warning("fallback crop failed", extra={"tool": "diagnose_crop"})
                    continue
                if tried[1] and tried[1][0][0].confidence in floor:
                    crop_id, (result, ranked) = other, tried
                    break
        args = args.model_copy(update={"crop": crop_id})
        escalate = not ranked or ranked[0][0].confidence == "low"

        diag_id = uuid.uuid4().hex[:12]
        crop = await ctx.store.get_crop(args.crop)
        crop_named = {
            "id": args.crop,
            "names": crop.names if crop else {"hi": args.crop, "en": args.crop},
        }
        candidates = [
            {
                "problem_id": p.id,
                "names": {k: p.names.get(k, "") for k in ("hi", "en")},
                "confidence": c.confidence,
                "matched": _matched(c, p),
            }
            for c, p in ranked
        ]
        crop_name = crop_named["names"].get(ctx.locale) or args.crop
        tpl = _t(ctx)
        out: list[Card] = []
        remedy_out = None
        if escalate:
            esc = _escalation(ctx, "low_confidence", "escalate_low", {})
            speak = esc.for_model["speak"]
            if candidates:
                out.append(
                    Card(
                        "diagnosis",
                        cards.diagnosis_card(ctx.now, diag_id, crop_named, candidates, True, speak),
                    )
                )
            assert esc.card is not None
            out.append(esc.card)
        else:
            top = ranked[0][1]
            if ranked[0][0].confidence == "high":
                speak = tpl["cause_high"].format(crop=crop_name, name=top.name(ctx.locale))
            else:
                names = f" {tpl['or']} ".join(p.name(ctx.locale) for _, p in ranked[:2])
                speak = tpl["cause_medium"].format(crop=crop_name, names=names)
            out.append(
                Card(
                    "diagnosis",
                    cards.diagnosis_card(ctx.now, diag_id, crop_named, candidates, False, speak),
                )
            )
            remedy_out = cards.remedy_card(ctx.now, diag_id, top, ctx.locale)
            out.append(Card("remedy", remedy_out.payload))
            speak = f"{speak} {remedy_out.speak}"

        prior = await ctx.store.list_diagnoses(ctx.farmer_id)
        first_use = not any(d.candidates for d in prior)
        if remedy_out is not None and (remedy_out.chemical or first_use):  # C-9
            note = tpl["disclaimer"]
            out.append(Card("notice", cards.disclaimer_card(ctx.now, note)))
            speak = f"{speak} {note}"

        plot = _find_plot(await ctx.store.list_plots(ctx.farmer_id), args.plot)
        await _save(ctx, diag_id, args, path, candidates, ranked, escalate, plot, result.model)
        log.info(
            "diagnosis saved",
            extra={"session_id": ctx.session_id, "tool": "diagnose_crop", "escalate": escalate},
        )
        for_model = {
            "speak": speak,
            "escalate": escalate,
            "candidates": [
                {"problem_id": c["problem_id"], "confidence": c["confidence"]} for c in candidates
            ],
        }
        return ToolResult(for_model, out[0], extra_cards=tuple(out[1:]))

    async def escalate_to_expert(ctx: ToolContext, args: EscalateArgs) -> ToolResult:
        return _escalation(ctx, args.reason, "escalate_asked", {})

    return (
        ToolDef(
            "diagnose_crop",
            "Diagnose a crop problem from the photo the farmer attached. Ask crop stage, last "
            "spray and spread first. Say the returned `speak` word for word; never name a "
            "product yourself.",
            DiagnoseArgs,
            diagnose_crop,
            kind="diagnosis",
        ),
        ToolDef(
            "escalate_to_expert",
            "Show the Kisan Call Centre number when the farmer needs an expert.",
            EscalateArgs,
            escalate_to_expert,
        ),
    )


async def _save(
    ctx: ToolContext,
    diag_id: str,
    args: DiagnoseArgs,
    path: str,
    candidates: list[dict[str, Any]],
    ranked: list[tuple[RawCandidate, Problem]],
    escalate: bool,
    plot: Plot | None,
    model: str,
) -> None:
    store = ctx.store
    top = ranked[0][1] if ranked and not escalate else None
    sources = list(dict.fromkeys(u for _, p in ranked for u in p.sources))
    if plot is not None:  # a new photo answers any open "send plot photo" ask for this plot
        for old in await store.list_diagnoses(ctx.farmer_id):
            if old.plot_id == plot.id and old.follow_up and old.follow_up.status == "open":
                done = old.follow_up.model_copy(update={"status": "done"})
                await store.put_diagnosis(ctx.farmer_id, old.model_copy(update={"follow_up": done}))
    await store.put_diagnosis(
        ctx.farmer_id,
        Diagnosis(
            id=diag_id,
            photo_path=path,
            crop=args.crop,
            plot_id=plot.id if plot else None,
            answers=_answers(args),  # NF-9: structured answers only, never the farmer's words
            candidates=candidates,
            remedy={"problem_id": top.id, "kb_version": top.raw["kb_version"]} if top else None,
            sources=sources,
            escalate=escalate,
            follow_up=FollowUp(due=ctx.today + timedelta(days=FOLLOW_UP_DAYS))
            if plot and not escalate
            else None,
            model=model,
            created_at=ctx.now,
        ),
    )
    await store.add_feed_item(
        ctx.farmer_id,
        FeedItem(
            id=f"diag-{diag_id}",
            agent="crop",
            kind="diagnosis",
            params={
                "diagnosis_id": diag_id,
                "crop": args.crop,
                "problem_id": top.id if top else None,
                "escalate": escalate,
            },
            card_type="diagnosis",
            ts=ctx.now,
        ),
    )


async def summary_today(ctx: SummaryContext) -> AgentSummary:
    """Roundup provider (HLD §13): open follow-ups that have come due, one per plot."""
    plots = {p.id: p for p in await ctx.store.list_plots(ctx.farmer.id)}
    due = [
        d
        for d in await ctx.store.list_diagnoses(ctx.farmer.id)
        if d.follow_up and d.follow_up.status == "open" and d.follow_up.due <= ctx.today
    ]
    names: list[str] = []
    for d in sorted(due, key=lambda d: d.follow_up.due):  # type: ignore[union-attr]
        plot = plots.get(d.plot_id or "")
        if plot is not None and plot.name not in names:
            names.append(plot.name)
    return AgentSummary(follow_ups=[BriefingFollowUp(kind="photo", plot_name=n) for n in names])
