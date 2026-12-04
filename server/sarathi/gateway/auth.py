from typing import Protocol


class AuthError(Exception):
    pass


class TokenVerifier(Protocol):
    async def verify(self, token: str) -> str:
        """Return the farmer_id for a valid Firebase ID token, else raise AuthError."""
        ...
