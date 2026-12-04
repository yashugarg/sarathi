"""Cloud Text-to-Speech for the Briefing MP3 (HLD §13). Only this module talks to the TTS API."""

from typing import Protocol

# Chirp 3 HD; same voice name as the Live voice (Despina) where the locale has it.
VOICES: dict[str, tuple[str, str]] = {  # locale -> (language_code, voice name)
    "hi": ("hi-IN", "hi-IN-Chirp3-HD-Despina"),
    "en": ("en-IN", "en-IN-Chirp3-HD-Despina"),
}


class Tts(Protocol):
    async def synthesize(self, text: str, locale: str) -> bytes:
        """MP3 bytes."""
        ...


class CloudTts:
    def __init__(self) -> None:
        self._client = None

    async def synthesize(self, text: str, locale: str) -> bytes:
        from google.cloud import texttospeech

        if self._client is None:
            self._client = texttospeech.TextToSpeechAsyncClient()
        language, voice = VOICES[locale]
        response = await self._client.synthesize_speech(
            input=texttospeech.SynthesisInput(text=text),
            voice=texttospeech.VoiceSelectionParams(language_code=language, name=voice),
            audio_config=texttospeech.AudioConfig(audio_encoding=texttospeech.AudioEncoding.MP3),
        )
        return response.audio_content


class FakeTts:
    """Records calls; the "audio" is the text's bytes so tests can see what was voiced."""

    def __init__(self) -> None:
        self.calls: list[tuple[str, str]] = []

    async def synthesize(self, text: str, locale: str) -> bytes:
        self.calls.append((text, locale))
        return text.encode()
