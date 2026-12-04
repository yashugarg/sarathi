"""POST /admin/demo/reset and /admin/demo/bind (HLD §16, §19). Admin token required."""

from collections.abc import Awaitable, Callable
from typing import Annotated, Any

from fastapi import APIRouter, Depends
from pydantic import BaseModel

from sarathi.admin.auth import require_admin
from sarathi.admin.seed import firestore_wipe, load_farmer
from sarathi.settings import Settings, get_settings
from sarathi.store.backend import Backend

router = APIRouter(prefix="/admin", dependencies=[Depends(require_admin)])

Wipe = Callable[[str], Awaitable[None]]
ClaimsSetter = Callable[[str, dict[str, Any]], None]


def get_seed_target(
    settings: Annotated[Settings, Depends(get_settings)],
) -> tuple[Backend, Wipe | None]:
    from google.cloud import firestore

    from sarathi.store.firestore import FirestoreBackend

    client = firestore.AsyncClient(project=settings.gcp_project)
    return FirestoreBackend(client), firestore_wipe(client)


def get_claims_setter() -> ClaimsSetter:
    import firebase_admin
    from firebase_admin import auth

    if not firebase_admin._apps:
        firebase_admin.initialize_app()
    return auth.set_custom_user_claims


class BindRequest(BaseModel):
    uid: str


@router.post("/demo/reset")
async def reset_demo(
    settings: Annotated[Settings, Depends(get_settings)],
    target: Annotated[tuple[Backend, Wipe | None], Depends(get_seed_target)],
) -> dict[str, Any]:
    backend, wipe = target
    count = await load_farmer(backend, settings.demo_farmer_id, wipe=wipe)
    return {"farmer_id": settings.demo_farmer_id, "documents": count}


@router.post("/demo/bind")
def bind_demo(
    body: BindRequest,
    settings: Annotated[Settings, Depends(get_settings)],
    set_claims: Annotated[ClaimsSetter, Depends(get_claims_setter)],
) -> dict[str, str]:
    # The app force-refreshes its ID token afterwards to pick the claim up (HLD §16).
    set_claims(body.uid, {"farmer_id": settings.demo_farmer_id})
    return {"uid": body.uid, "farmer_id": settings.demo_farmer_id}
