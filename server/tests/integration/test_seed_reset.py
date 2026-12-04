"""reset restores the seed exactly after edits (needs the Firestore emulator)."""

import os

import pytest
from google.cloud import firestore

from sarathi.admin.seed import build_farmer_docs, firestore_wipe, load_farmer, load_seed
from sarathi.store.firestore import FirestoreBackend

pytestmark = pytest.mark.skipif(
    not os.environ.get("FIRESTORE_EMULATOR_HOST"), reason="needs the Firestore emulator"
)


async def test_reset_wipes_edits_and_restores_the_seed():
    db = firestore.AsyncClient(project="sarathi-516213")
    backend, wipe = FirestoreBackend(db), firestore_wipe(db)
    await load_farmer(backend, "demo_ramesh")
    await db.document("farmers/demo_ramesh/parties/ramu").update({"balance_paise": 1})
    await db.document("farmers/demo_ramesh/entries/stray").set({"amount_paise": 5})

    await load_farmer(backend, "demo_ramesh", wipe=wipe)

    ramu = (await db.document("farmers/demo_ramesh/parties/ramu").get()).to_dict()
    assert ramu["balance_paise"] == 240_000
    assert not (await db.document("farmers/demo_ramesh/entries/stray").get()).exists
    paths = {d.reference.path async for d in db.collection("farmers/demo_ramesh/entries").stream()}
    assert paths == {p for p in build_farmer_docs(load_seed(), "demo_ramesh") if "/entries/" in p}
