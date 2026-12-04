"""Cloud Storage for Firebase: Briefing MP3s at `briefings/{farmer_id}/...` (read by the owner)."""

import asyncio
from typing import Protocol


class AudioStore(Protocol):
    async def put(self, path: str, data: bytes) -> None: ...


class CloudAudioStore:
    def __init__(self, bucket: str):
        self._bucket = bucket

    async def put(self, path: str, data: bytes) -> None:
        from google.cloud import storage

        def upload() -> None:
            blob = storage.Client().bucket(self._bucket).blob(path)
            blob.upload_from_string(data, content_type="audio/mpeg")

        await asyncio.to_thread(upload)


class FakeAudioStore:
    def __init__(self) -> None:
        self.files: dict[str, bytes] = {}

    async def put(self, path: str, data: bytes) -> None:
        self.files[path] = data
