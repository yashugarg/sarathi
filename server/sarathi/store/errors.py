class StoreError(Exception):
    """Base for store failures; callers turn these into a gentle Hindi fallback (NF-8)."""


class NotFound(StoreError):
    pass


class DraftNotOpen(StoreError):
    """The Draft was cancelled or expired, so it can no longer become an Entry."""


class DraftIncomplete(StoreError):
    """The Draft still has missing fields."""


class DraftVersionMismatch(StoreError):
    """The Draft changed (amend) after the version the farmer confirmed was shown."""
