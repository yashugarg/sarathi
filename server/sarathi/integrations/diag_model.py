"""Diagnosis model client (HLD §12): photo, words and a crop's Problem list in, Problem ids out.

The model only picks ids and confidence; every remedy word comes from the Crop KB (invariant 6).
Only this module talks to Gemini for diagnosis. `diag_location` is `global`: gemini-3.8-flash
returns 404 in us-central1.
"""

import asyncio
import json
from dataclasses import dataclass, field
from typing import Literal, Protocol

from pydantic import BaseModel, Field

from sarathi.settings import Settings

Confidence = Literal["high", "medium", "low"]

INSTRUCTION = """You triage crop problems from a farmer's photo.
Pick up to 3 problems, most likely first, ONLY from the numbered Problem list given below, using
the exact problem_id. For each give confidence (high, medium or low) and the numbers of the listed
symptoms that you can see or that the farmer described. If the photo does not clearly show any
listed problem, or it is not this crop, return an empty list. Never invent a problem_id."""


class RawCandidate(BaseModel):
    problem_id: str
    confidence: Confidence
    matched_symptoms: list[int] = Field(default_factory=list)


class RawDiagnosis(BaseModel):
    candidates: list[RawCandidate] = Field(default_factory=list)


@dataclass(frozen=True)
class DiagRequest:
    image: bytes
    mime: str
    crop: str
    problems_text: str  # the crop's whole KB, rendered by the caller
    farmer_words: str = ""
    answers: dict[str, str | int | float] = field(default_factory=dict)


@dataclass(frozen=True)
class DiagResult:
    candidates: list[RawCandidate]
    model: str


class DiagModel(Protocol):
    async def diagnose(self, req: DiagRequest) -> DiagResult: ...


def _prompt(req: DiagRequest) -> str:
    answers = "\n".join(f"- {k}: {v}" for k, v in req.answers.items()) or "- none"
    return (
        f"Crop: {req.crop}\nFarmer said: {req.farmer_words or '(nothing)'}\n"
        f"Farmer answers:\n{answers}\n\nProblem list:\n{req.problems_text}"
    )


class GeminiDiagModel:
    def __init__(self, settings: Settings):
        self._settings = settings
        self._client = None

    def _get_client(self):  # lazy: unit tests and cold start never build it
        from google import genai

        if self._client is None:
            s = self._settings
            self._client = (
                genai.Client(vertexai=True, project=s.gcp_project, location=s.diag_location)
                if s.google_genai_use_vertexai
                else genai.Client(api_key=s.google_api_key.get_secret_value())  # type: ignore[union-attr]
            )
        return self._client

    async def diagnose(self, req: DiagRequest) -> DiagResult:
        from google.genai import types

        model = self._settings.diag_model
        response = await self._get_client().aio.models.generate_content(
            model=model,
            contents=[types.Part.from_bytes(data=req.image, mime_type=req.mime), _prompt(req)],
            config=types.GenerateContentConfig(
                system_instruction=INSTRUCTION,
                response_mime_type="application/json",
                response_schema=RawDiagnosis,
                temperature=0.0,
            ),
        )
        raw = RawDiagnosis.model_validate(json.loads(response.text or "{}"))
        return DiagResult(raw.candidates, model)


class FakeDiagModel:
    """Returns a scripted result and records requests."""

    def __init__(
        self,
        candidates: list[RawCandidate] | None = None,
        model: str = "fake-diag",
        by_crop: dict[str, list[RawCandidate]] | None = None,
        delays: dict[str, float] | None = None,
    ):
        self.candidates = candidates or []
        self.by_crop = by_crop  # when set, the candidates for each crop asked about
        self.delays = delays or {}  # crop -> seconds the call takes
        self.model = model
        self.requests: list[DiagRequest] = []

    async def diagnose(self, req: DiagRequest) -> DiagResult:
        self.requests.append(req)
        if req.crop in self.delays:
            await asyncio.sleep(self.delays[req.crop])
        found = self.by_crop.get(req.crop, []) if self.by_crop is not None else self.candidates
        return DiagResult(list(found), self.model)
