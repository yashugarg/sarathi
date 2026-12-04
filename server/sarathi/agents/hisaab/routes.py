"""REST tap routes (HLD §9.2: a tap through REST works with no Session at all)."""

from collections.abc import Callable
from datetime import datetime

from fastapi import APIRouter, Header, HTTPException
from fastapi.responses import JSONResponse
from pydantic import BaseModel

from sarathi.agents.hisaab import tools
from sarathi.coordinator.gate import ConfirmGate
from sarathi.coordinator.registry import ToolContext
from sarathi.gateway.auth import AuthError, TokenVerifier
from sarathi.gateway.results import ToolResult
from sarathi.store.service import Store

_REFUSED_STATUS = {"not_found": 404}


class ConfirmBody(BaseModel):
    card_version: int


def build_router(verifier: TokenVerifier, store: Store, now: Callable[[], datetime]) -> APIRouter:
    router = APIRouter(prefix="/v1")

    async def context(authorization: str | None) -> ToolContext:
        token = (authorization or "").removeprefix("Bearer ").strip()
        try:
            farmer_id = await verifier.verify(token)
        except AuthError:
            raise HTTPException(401, "unauthorized") from None
        farmer = await store.get_farmer(farmer_id)
        locale = farmer.locale if farmer else "hi"
        gate = ConfirmGate(store, farmer_id, locale, now)
        return ToolContext(farmer_id, "rest", locale, now(), store, gate)

    def respond(result: ToolResult) -> JSONResponse:
        if result.card is None:
            code = _REFUSED_STATUS.get(result.for_model.get("status", ""), 409)
            return JSONResponse(
                {"error": result.for_model.get("status"), "speak": result.for_model["speak"]}, code
            )
        return JSONResponse(
            {
                "card_type": result.card.card_type,
                "card_id": result.card.card_id,
                "replaces": result.card.replaces,
                "payload": result.card.payload,
            }
        )

    @router.post("/drafts/{ref}")
    async def draft_action(
        ref: str, body: ConfirmBody | None = None, authorization: str | None = Header(None)
    ) -> JSONResponse:
        draft_id, _, action = ref.partition(":")
        ctx = await context(authorization)
        if action == "confirm":
            if body is None:
                raise HTTPException(422, "card_version is required")
            return respond(
                await tools.confirm_draft(ctx, draft_id, via="tap", card_version=body.card_version)
            )
        if action == "cancel":
            return respond(await tools.cancel_draft(ctx, draft_id))
        raise HTTPException(404, "unknown action")

    @router.post("/entries/{ref}")
    async def entry_action(ref: str, authorization: str | None = Header(None)) -> JSONResponse:
        entry_id, _, action = ref.partition(":")
        if action != "undo":
            raise HTTPException(404, "unknown action")
        return respond(await tools.undo_entry(await context(authorization), entry_id))

    return router
