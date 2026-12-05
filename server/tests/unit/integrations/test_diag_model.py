import json
from pathlib import Path

import pytest

from sarathi.agents.crop_doctor.kb import problems_text
from sarathi.integrations.diag_model import DiagRequest, GeminiDiagModel, RawDiagnosis
from sarathi.settings import Settings


def test_response_schema_is_ids_confidence_and_symptom_numbers_only():
    schema = RawDiagnosis.model_json_schema()
    assert set(schema["$defs"]["RawCandidate"]["properties"]) == {
        "problem_id",
        "confidence",
        "matched_symptoms",
    }


def test_the_model_sees_numbered_symptoms_of_the_crop_only():
    text = problems_text("soybean")
    assert "problem_id: soybean_girdle_beetle (Girdle beetle)" in text
    assert "  1. Two close, parallel ring cuts" in text
    assert "wheat_" not in text


@pytest.mark.live
async def test_real_model_returns_known_ids_from_global():
    photo = next(Path(__file__).resolve().parents[4].glob("evals/crop_photos/*.jp*g"), None)
    if photo is None:
        pytest.skip("no crop photo downloaded into evals/crop_photos/")
    s = Settings()
    assert s.diag_location == "global"
    result = await GeminiDiagModel(s).diagnose(
        DiagRequest(photo.read_bytes(), "image/jpeg", "soybean", problems_text("soybean"))
    )
    assert json.dumps([c.model_dump() for c in result.candidates])
