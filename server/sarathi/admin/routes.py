"""POST /admin/demo/reset and /admin/demo/bind (HLD §16, §19). Admin token required."""

from collections.abc import Callable
from typing import Annotated, Any

from fastapi import APIRouter, Depends
from pydantic import BaseModel

from sarathi.admin.auth import require_admin
from sarathi.admin.seed import FirestoreTree, TreeSink, load_farmer
from sarathi.settings import Settings, get_settings

router = APIRouter(prefix="/admin", dependencies=[Depends(require_admin)])

ClaimsSetter = Callable[[str, dict[str, Any]], None]


def get_tree_sink() -> TreeSink:
    from google.cloud import firestore

    return FirestoreTree(firestore.AsyncClient())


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
    sink: Annotated[TreeSink, Depends(get_tree_sink)],
) -> dict[str, Any]:
    count = await load_farmer(sink, settings.demo_farmer_id)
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
