"""Negative and positive tests for /internal/* (OIDC) and /admin/* (token) guards (HLD §16).

The OIDC path runs the real google-auth verification; only the HTTP fetch of Google's signing
certs is faked, with a throwaway key whose cert we serve.
"""

import datetime as dt
import json
import time

import pytest
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import NameOID
from fastapi import Depends, FastAPI
from fastapi.testclient import TestClient
from google.auth import crypt, jwt
from pydantic import SecretStr

from sarathi.admin.auth import get_cert_transport, require_admin, require_scheduler
from sarathi.settings import Settings, get_settings

SERVICE_URL = "https://sarathi-api-test.run.app"
INVOKER = "scheduler-invoker@sarathi-516213.iam.gserviceaccount.com"


@pytest.fixture(scope="module")
def key_and_cert():
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "test")])
    now = dt.datetime.now(dt.UTC)
    cert = (
        x509.CertificateBuilder()
        .subject_name(name)
        .issuer_name(name)
        .public_key(key.public_key())
        .serial_number(1)
        .not_valid_before(now - dt.timedelta(days=1))
        .not_valid_after(now + dt.timedelta(days=1))
        .sign(key, hashes.SHA256())
    )
    pem_key = key.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    )
    return pem_key, cert.public_bytes(serialization.Encoding.PEM).decode()


class FakeCertTransport:
    """Stands in for google.auth.transport.Request: answers Google's cert endpoint."""

    def __init__(self, cert_pem: str):
        self._body = json.dumps({"k1": cert_pem}).encode()

    def __call__(self, url, method="GET", body=None, headers=None, timeout=None, **kwargs):
        class Response:
            status = 200
            data = self._body
            headers = {}

        return Response()


@pytest.fixture
def client(key_and_cert):
    pem_key, cert_pem = key_and_cert
    app = FastAPI()

    @app.post("/internal/ping", dependencies=[Depends(require_scheduler)])
    def internal_ping():
        return {"ok": True}

    @app.post("/admin/ping", dependencies=[Depends(require_admin)])
    def admin_ping():
        return {"ok": True}

    app.dependency_overrides[get_settings] = lambda: Settings(
        service_url=SERVICE_URL, admin_token=SecretStr("s3cret"), gcp_project="sarathi-516213"
    )
    app.dependency_overrides[get_cert_transport] = lambda: FakeCertTransport(cert_pem)
    return TestClient(app)


def _token(pem_key, *, aud=SERVICE_URL, email=INVOKER, email_verified=True):
    signer = crypt.RSASigner.from_string(pem_key, "k1")
    now = int(time.time())
    claims = {
        "iss": "https://accounts.google.com",
        "aud": aud,
        "email": email,
        "email_verified": email_verified,
        "iat": now,
        "exp": now + 600,
    }
    return jwt.encode(signer, claims, key_id="k1").decode()


def _bearer(t):
    return {"Authorization": f"Bearer {t}"}


def test_internal_accepts_scheduler_token(client, key_and_cert):
    r = client.post("/internal/ping", headers=_bearer(_token(key_and_cert[0])))
    assert r.status_code == 200


def test_internal_without_token_is_401(client):
    assert client.post("/internal/ping").status_code == 401


def test_internal_garbage_token_is_401(client):
    assert client.post("/internal/ping", headers=_bearer("not-a-jwt")).status_code == 401


def test_internal_wrong_audience_is_401(client, key_and_cert):
    t = _token(key_and_cert[0], aud="https://evil.example.com")
    assert client.post("/internal/ping", headers=_bearer(t)).status_code == 401


def test_internal_wrong_service_account_is_401(client, key_and_cert):
    t = _token(key_and_cert[0], email="other@sarathi-516213.iam.gserviceaccount.com")
    assert client.post("/internal/ping", headers=_bearer(t)).status_code == 401


def test_internal_unverified_email_is_401(client, key_and_cert):
    t = _token(key_and_cert[0], email_verified=False)
    assert client.post("/internal/ping", headers=_bearer(t)).status_code == 401


def test_internal_token_signed_by_unknown_key_is_401(client):
    other = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    pem = other.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    )
    assert client.post("/internal/ping", headers=_bearer(_token(pem))).status_code == 401


def test_admin_accepts_right_token(client):
    assert client.post("/admin/ping", headers={"X-Admin-Token": "s3cret"}).status_code == 200


def test_admin_wrong_or_missing_token_is_401(client):
    assert client.post("/admin/ping", headers={"X-Admin-Token": "nope"}).status_code == 401
    assert client.post("/admin/ping").status_code == 401


def test_admin_is_closed_when_no_token_is_configured(client):
    client.app.dependency_overrides[get_settings] = lambda: Settings(admin_token=None)
    assert client.post("/admin/ping", headers={"X-Admin-Token": ""}).status_code == 401
