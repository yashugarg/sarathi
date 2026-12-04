"""Load seed/demo_farmer.yaml into Firestore (the emulator when FIRESTORE_EMULATOR_HOST is set).

    cd server && uv run python ../seed/load.py [farmer_id]

Wipes and rewrites farmers/<farmer_id> (default: DEMO_FARMER_ID). The logic lives in
sarathi/admin/seed.py so POST /admin/demo/reset runs exactly the same code.
"""

import asyncio
import sys

from google.cloud import firestore

from sarathi.admin.seed import firestore_wipe, load_farmer
from sarathi.settings import get_settings
from sarathi.store.firestore import FirestoreBackend


async def main(farmer_id: str) -> None:
    client = firestore.AsyncClient(project=get_settings().gcp_project)
    count = await load_farmer(FirestoreBackend(client), farmer_id, wipe=firestore_wipe(client))
    print(f"loaded {count} documents into farmers/{farmer_id}")


if __name__ == "__main__":
    asyncio.run(main(sys.argv[1] if len(sys.argv) > 1 else get_settings().demo_farmer_id))
