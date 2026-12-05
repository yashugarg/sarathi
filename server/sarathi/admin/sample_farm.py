"""Sample farm: a per-account copy of the demo seed (PRD O-1, HLD §16)."""

from collections.abc import Awaitable, Callable
from datetime import datetime

from sarathi.admin.seed import load_farmer
from sarathi.agents.profile.tools import CONSENT_VERSION, STEPS
from sarathi.store.backend import Backend


async def copy_sample_farm(
    backend: Backend,
    uid: str,
    now: datetime,
    *,
    wipe: Callable[[str], Awaitable[None]] | None = None,
) -> int:
    """(Re)write `farmers/{uid}` from the demo seed; returns the document count.

    The sample path skips voice onboarding, so it records consent and every onboarding step
    itself (otherwise `profile.tools.next_step` would send the farmer into onboarding).
    """
    count = await load_farmer(backend, uid, wipe=wipe)
    await backend.set(
        f"farmers/{uid}",
        {
            "consent": {"version": CONSENT_VERSION, "at": now},
            "onboarding_done": list(STEPS[1:]),
            "sample": True,  # marks the tree as replaceable by a reset
        },
        merge=True,
    )
    return count
