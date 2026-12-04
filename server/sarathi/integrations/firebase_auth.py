import asyncio

from google.auth.transport import requests as google_requests
from google.oauth2 import id_token

from sarathi.gateway.auth import AuthError


class FirebaseTokenVerifier:
    """Verifies a Firebase ID token and reads the `farmer_id` custom claim (HLD §7.2)."""

    def __init__(self, project_id: str):
        self._project_id = project_id
        self._request = google_requests.Request()

    async def verify(self, token: str) -> str:
        try:
            claims = await asyncio.to_thread(
                id_token.verify_firebase_token, token, self._request, self._project_id
            )
        except ValueError as exc:
            raise AuthError(str(exc)) from exc
        farmer_id = claims.get("farmer_id")
        if not farmer_id:
            raise AuthError("token has no farmer_id claim")
        return farmer_id
