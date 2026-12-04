"""reset restores the seed exactly, even after the farmer's tree was edited (needs `make emulators`)."""

import os

import pytest
from google.cloud import firestore

from sarathi.admin.seed import FirestoreTree, build_farmer_docs, load_farmer, load_seed

pytestmark = pytest.mark.skipif(
    not os.environ.get("FIRESTORE_EMULATOR_HOST"), reason="needs the Firestore emulator"
)


async def test_reset_wipes_edits_and_restores_the_seed():
    db = firestore.AsyncClient(project="sarathi-516213")
    sink = FirestoreTree(db)
    await load_farmer(sink, "demo_ramesh")
    await db.document("farmers/demo_ramesh/parties/ramu").update({"balance_paise": 1})
    await db.document("farmers/demo_ramesh/entries/stray").set({"amount_paise": 5})

    await load_farmer(sink, "demo_ramesh")

    ramu = (await db.document("farmers/demo_ramesh/parties/ramu").get()).to_dict()
    assert ramu["balance_paise"] == 240_000
    assert not (await db.document("farmers/demo_ramesh/entries/stray").get()).exists
    paths = {d.reference.path async for d in db.collection("farmers/demo_ramesh/entries").stream()}
    assert paths == {p for p in build_farmer_docs(load_seed(), "demo_ramesh") if "/entries/" in p}
