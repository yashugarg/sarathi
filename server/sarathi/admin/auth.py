"""Auth guards for `/internal/*` and `/admin/*` (HLD §16).

Cloud Run allows unauthenticated invocation, so IAM does not protect these routes; we do.
"""

import secrets
from typing import Annotated

from fastapi import Depends, Header, HTTPException
from google.auth.transport import Request as GoogleRequest
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token

from sarathi.settings import Settings, get_settings

SCHEDULER_ACCOUNT = "scheduler-invoker"


def get_cert_transport() -> GoogleRequest:
    """Seam for Google's signing-cert fetch; tests serve their own cert."""
    return google_requests.Request()


def _unauthorized() -> HTTPException:
    return HTTPException(status_code=401, detail="unauthorized")


def require_scheduler(
    settings: Annotated[Settings, Depends(get_settings)],
    transport: Annotated[GoogleRequest, Depends(get_cert_transport)],
    authorization: Annotated[str | None, Header()] = None,
) -> None:
    if (
        not authorization
        or not authorization.lower().startswith("bearer ")
        or not settings.service_url
    ):
        raise _unauthorized()
    try:
        claims = id_token.verify_oauth2_token(
            authorization[7:], transport, audience=settings.service_url
        )
    except ValueError:  # bad signature, expiry, audience or malformed token
        raise _unauthorized() from None
    expected = f"{SCHEDULER_ACCOUNT}@{settings.gcp_project}.iam.gserviceaccount.com"
    if not claims.get("email_verified") or claims.get("email") != expected:
        raise _unauthorized()


def require_admin(
    settings: Annotated[Settings, Depends(get_settings)],
    x_admin_token: Annotated[str | None, Header()] = None,
) -> None:
    expected = settings.admin_token.get_secret_value() if settings.admin_token else ""
    if not expected or not x_admin_token:
        raise _unauthorized()
    if not secrets.compare_digest(x_admin_token.encode(), expected.encode()):
        raise _unauthorized()
