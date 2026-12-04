import os
import socket

import pytest

from sarathi.store.firestore import firestore_store
from tests.store_contract import *  # noqa: F403

HOST = os.environ.get("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8081")


def _up() -> bool:
    h, p = HOST.rsplit(":", 1)
    try:
        socket.create_connection((h, int(p)), timeout=0.5).close()
        return True
    except OSError:
        return False


@pytest.fixture
async def store():
    if not _up():
        pytest.skip("Firestore emulator not running (make emulators)")
    os.environ["FIRESTORE_EMULATOR_HOST"] = HOST
    from google.cloud import firestore

    client = firestore.AsyncClient(project="sarathi-516213")
    yield firestore_store(client)
    client.close()
