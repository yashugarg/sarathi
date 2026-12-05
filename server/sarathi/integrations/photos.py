"""Crop photos the app uploaded to Storage at `uploads/{farmer_id}/...` (HLD §12, §16)."""

import asyncio
from typing import Protocol


class PhotoStore(Protocol):
    async def get(self, path: str) -> bytes: ...


class CloudPhotoStore:
    def __init__(self, bucket: str):
        self._bucket = bucket

    async def get(self, path: str) -> bytes:
        from google.cloud import storage

        def download() -> bytes:
            return storage.Client().bucket(self._bucket).blob(path).download_as_bytes()

        return await asyncio.to_thread(download)


class FakePhotoStore:
    def __init__(self, files: dict[str, bytes] | None = None):
        self.files = files or {}

    async def get(self, path: str) -> bytes:
        return self.files[path]
