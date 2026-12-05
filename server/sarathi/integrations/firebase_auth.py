import asyncio

from google.auth.transport import requests as google_requests
from google.oauth2 import id_token

from sarathi.gateway.auth import AuthError


class FirebaseTokenVerifier:
    """Verifies a Firebase ID token and reads the `farmer_id` custom claim (HLD §7.2)."""

    def __init__(self, project_id: str):
        self._project_id = project_id
        self._request = google_requests.Request()

    async def _claims(self, token: str) -> dict:
        try:
            return await asyncio.to_thread(
                id_token.verify_firebase_token, token, self._request, self._project_id
            )
        except ValueError as exc:
            raise AuthError(str(exc)) from exc

    async def verify_identity(self, token: str) -> tuple[str, str | None]:
        """(uid, farmer_id claim or None), for routes that run before the claim exists."""
        claims = await self._claims(token)
        uid = claims.get("user_id") or claims.get("sub")
        if not uid:
            raise AuthError("token has no uid")
        return uid, claims.get("farmer_id")

    async def verify(self, token: str) -> str:
        claims = await self._claims(token)
        farmer_id = claims.get("farmer_id")
        if not farmer_id:
            raise AuthError("token has no farmer_id claim")
        return farmer_id
