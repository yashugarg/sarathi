import pytest

from sarathi.store.memory import memory_store
from tests.store_contract import *  # noqa: F403


@pytest.fixture
def store():
    return memory_store()
