"""Profile Tools. Areas are converted in domain/units.py; every answer is saved at once so a
dropped Session keeps everything answered so far (HLD §10.4)."""

import hashlib
from typing import Any, Literal

from pydantic import BaseModel, Field

from sarathi.coordinator.registry import ToolContext
from sarathi.domain.ledger import Party, PartyKind
from sarathi.domain.units import UnknownDistrictError, bigha_to_acres
from sarathi.gateway.results import Card, ToolResult
from sarathi.i18n import load_templates
from sarathi.store.models import Consent, Farmer, Plot
from sarathi.store.service import DEFAULT_SEASON

CONSENT_VERSION = "2026-12"  # bump when the notice wording changes
STEPS = ("consent", "language", "name", "location", "crops", "plots", "mandis", "workers", "dealer")
Step = Literal["language", "name", "location", "crops", "plots", "mandis", "workers", "dealer"]


class NoArgs(BaseModel):
    pass


class CropArea(BaseModel):
    crop: str = Field(description="Crop id in English, e.g. soybean, wheat, chana.")
    area: float = Field(gt=0)
    unit: Literal["bigha", "acre"]


class PlotArg(BaseModel):
    name: str
    area: float = Field(gt=0)
    unit: Literal["bigha", "acre"]
    crop: str | None = None


class UpdateProfileArgs(BaseModel):
    locale: Literal["hi", "en"] | None = None
    name: str | None = None
    village: str | None = None
    district: str | None = None
    bigha_acres_factor: float | None = Field(
        None, gt=0, description="Acres per bigha, only if the farmer states it."
    )
    crops: list[CropArea] | None = None
    plots: list[PlotArg] | None = None
    mandi_ids: list[str] | None = Field(None, description="Ids from suggested_mandis.")
    workers: list[str] | None = Field(None, description="Names of regular workers.")
    dealer: str | None = Field(None, description="Name of the main dealer.")
    skip: list[Step] | None = Field(None, description="Steps the farmer chose to skip.")


class PermissionArgs(BaseModel):
    permission: Literal["mic", "camera", "notifications"]


def _t(ctx: ToolContext) -> dict[str, Any]:
    return load_templates(ctx.locale, "profile")


def _notice(ctx: ToolContext, kind: str, code: str, speak: str, **params: Any) -> Card:
    payload: dict[str, Any] = {
        "speak": speak,
        "as_of": ctx.now.isoformat(timespec="seconds"),
        "source": "system",
        "notice_kind": kind,
        "code": code,
    }
    if params:
        payload["params"] = params
    return Card("notice", payload)


def _pid(prefix: str, name: str) -> str:
    return f"{prefix}_{hashlib.sha1(name.strip().lower().encode()).hexdigest()[:8]}"


def next_step(farmer: Farmer) -> str:
    """First step not yet answered or skipped; a restarted Session resumes here."""
    if farmer.consent is None:
        return "consent"
    return next((s for s in STEPS[1:] if s not in farmer.onboarding_done), "done")


def _no_farmer(ctx: ToolContext) -> ToolResult:
    return ToolResult({"error": "no_farmer", "speak": _t(ctx)["no_farmer"]})


async def onboarding_next(ctx: ToolContext, _: NoArgs) -> ToolResult:
    farmer = await ctx.store.get_farmer(ctx.farmer_id)
    if farmer is None:
        return _no_farmer(ctx)
    step = next_step(farmer)
    if step == "consent":
        speak = _t(ctx)["consent"]
        return ToolResult(
            {"step": step, "speak": speak}, _notice(ctx, "consent", "onboarding", speak)
        )
    out: dict[str, Any] = {"step": step, "speak": _t(ctx)["ask"][step]}
    if step == "mandis":
        out["suggested_mandis"] = await _suggest(ctx, farmer)
    return ToolResult(out)


async def _suggest(ctx: ToolContext, farmer: Farmer) -> list[dict[str, Any]]:
    district = (farmer.district or "").strip().lower()
    mandis = await ctx.store.list_mandis()
    near = [m for m in mandis if m.district.lower() == district] or mandis
    return [{"id": m.id, "names": m.names} for m in near]


async def record_consent(ctx: ToolContext, _: NoArgs) -> ToolResult:
    farmer = await ctx.store.get_farmer(ctx.farmer_id)
    if farmer is None:
        return _no_farmer(ctx)
    if farmer.consent is None:
        farmer = farmer.model_copy(update={"consent": Consent(version=CONSENT_VERSION, at=ctx.now)})
        await ctx.store.put_farmer(farmer)
    return ToolResult({"step": next_step(farmer), "speak": _t(ctx)["consent_saved"]})


async def request_permission(ctx: ToolContext, a: PermissionArgs) -> ToolResult:
    speak = _t(ctx)["permission"][a.permission]
    card = _notice(ctx, "info", f"permission_{a.permission}", speak, permission=a.permission)
    return ToolResult({"speak": speak}, card)


def _acres(area: float, unit: str, district: str, factor: float | None) -> float:
    return bigha_to_acres(area, district, factor) if unit == "bigha" else round(area, 4)


async def update_profile(ctx: ToolContext, a: UpdateProfileArgs) -> ToolResult:
    farmer = await ctx.store.get_farmer(ctx.farmer_id)
    if farmer is None:
        return _no_farmer(ctx)
    t = _t(ctx)
    if farmer.consent is None:  # O-4: nothing else is saved before consent
        return ToolResult(
            {"error": "consent_needed", "step": "consent", "speak": t["consent_needed"]},
            _notice(ctx, "consent", "onboarding", t["consent"]),
        )

    district = a.district or farmer.district or ""
    factor = a.bigha_acres_factor or farmer.bigha_acres_factor
    try:  # converted up front so a missing factor saves nothing (O-8)
        crop_acres = [_acres(c.area, c.unit, district, factor) for c in a.crops or []]
        plot_acres = [_acres(p.area, p.unit, district, factor) for p in a.plots or []]
    except UnknownDistrictError:
        return ToolResult({"error": "need_bigha_factor", "speak": t["need_factor"]})

    done = set(farmer.onboarding_done) | set(a.skip or [])
    update: dict[str, Any] = {
        f: getattr(a, f)
        for f in ("name", "village", "district", "locale", "bigha_acres_factor")
        if getattr(a, f) is not None
    }
    done |= {s for s, on in (("language", a.locale), ("name", a.name)) if on}
    if a.village or a.district:
        done.add("location")

    season = farmer.current_season_id or DEFAULT_SEASON
    saved: list[tuple[str, float, float]] = []  # crop, bigha as said (0 if acres), acres
    for c, acres in zip(a.crops or [], crop_acres, strict=True):
        plot = Plot(
            id=_pid("crop", c.crop), name=c.crop, area_acres=acres, crop_by_season={season: c.crop}
        )
        await ctx.store.put_plot(ctx.farmer_id, plot)
        update.setdefault("main_crop", farmer.main_crop or c.crop)
        saved.append((c.crop, c.area if c.unit == "bigha" else 0, acres))
        done.add("crops")
    for p, acres in zip(a.plots or [], plot_acres, strict=True):
        by_season = {season: p.crop} if p.crop else {}
        plot = Plot(
            id=_pid("plot", p.name), name=p.name, area_acres=acres, crop_by_season=by_season
        )
        await ctx.store.put_plot(ctx.farmer_id, plot)
        done.add("plots")

    unknown: list[str] = []
    if a.mandi_ids is not None:
        known = {m.id for m in await ctx.store.list_mandis()}
        update["mandi_ids"] = [m for m in a.mandi_ids if m in known]
        unknown = [m for m in a.mandi_ids if m not in known]
        done.add("mandis")
    existing = {p.name.strip().lower() for p in await ctx.store.list_parties(ctx.farmer_id)}
    for kind, names, step in (
        (PartyKind.LABOURER, a.workers or [], "workers"),
        (PartyKind.DEALER, [a.dealer] if a.dealer else [], "dealer"),
    ):
        for n in names:
            if n.strip().lower() not in existing:
                party = Party(id=_pid("party", n), name=n.strip(), kind=kind)
                await ctx.store.put_party(ctx.farmer_id, party)
        if names:
            done.add(step)

    farmer = farmer.model_copy(
        update={**update, "onboarding_done": [s for s in STEPS if s in done]}
    )
    await ctx.store.put_farmer(farmer)

    speaks = [
        t["saved_area"].format(crop=c, bigha=f"{b:g}", acres=f"{ac:g}") if b else t["saved"]
        for c, b, ac in saved
    ] or [t["saved"]]
    step = next_step(farmer)
    out: dict[str, Any] = {"step": step, "speak": " ".join(speaks)}
    if unknown:
        out["unknown_mandis"] = unknown
    if step == "mandis":
        out["suggested_mandis"] = await _suggest(ctx, farmer)
    if saved:
        out["crops_saved"] = [{"crop": c, "acres": ac} for c, _, ac in saved]
    card = await _profile_card(ctx, farmer) if step == "done" else None
    return ToolResult(out, card, context_update=f"[profile updated; next step: {step}]")


async def _profile_card(ctx: ToolContext, farmer: Farmer) -> Card:
    store = ctx.store

    async def named(kind: str, item_id: str) -> dict[str, Any]:
        item = await (store.get_mandi(item_id) if kind == "mandi" else store.get_crop(item_id))
        names = item.names if item else {}
        hi, en = names.get("hi", item_id), names.get("en", item_id)
        return {"id": item_id, "names": {"hi": hi, "en": en}}

    plots = await store.list_plots(ctx.farmer_id)
    crops = [
        {"crop": await named("crop", c), "area_acres": p.area_acres}
        for p in plots
        for c in p.crop_by_season.values()
    ]
    parties = await store.list_parties(ctx.farmer_id)
    payload: dict[str, Any] = {
        "speak": _t(ctx)["profile_card"].format(name=farmer.name),
        "as_of": ctx.now.isoformat(timespec="seconds"),
        "source": "profile",
        "name": farmer.name,
        "workers": [p.name for p in parties if p.kind == PartyKind.LABOURER],
        "crops": crops,
        "mandis": [await named("mandi", m) for m in farmer.mandi_ids],
    }
    for k in ("village", "district"):
        if getattr(farmer, k):
            payload[k] = getattr(farmer, k)
    return Card("profile", payload)
