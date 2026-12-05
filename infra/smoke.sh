#!/usr/bin/env bash
# Checks the runtime identity: as sarathi-api, call Vertex Gemini (text and Live) and read a secret (ticket 08).
# Model locations differ (ADR-0006): gemini-3.8-flash is served only from `global`, gemini-3.8-live only
# from us-central1. Calling either in the other location returns 404.
set -euo pipefail

PROJECT="${PROJECT:-sarathi-516213}"
REGION="${REGION:-us-central1}"          # Live model location (GCP_LOCATION)
MODEL="${MODEL:-gemini-3.8-flash}"
DIAG_LOCATION="${DIAG_LOCATION:-global}" # text/diagnosis model location
LIVE_MODEL="${LIVE_MODEL:-gemini-3.8-live}"
SA="sarathi-api@${PROJECT}.iam.gserviceaccount.com"
REPO_ROOT="$(git rev-parse --show-toplevel)"

token="$(gcloud auth print-access-token --impersonate-service-account="$SA" 2>/dev/null)"

if [[ "$DIAG_LOCATION" == "global" ]]; then host="aiplatform.googleapis.com"; else host="${DIAG_LOCATION}-aiplatform.googleapis.com"; fi

echo "== Vertex $MODEL ($DIAG_LOCATION) as $SA"
curl -sS -X POST -H "Authorization: Bearer $token" -H "Content-Type: application/json" \
  "https://${host}/v1/projects/${PROJECT}/locations/${DIAG_LOCATION}/publishers/google/models/${MODEL}:generateContent" \
  -d '{"contents":[{"role":"user","parts":[{"text":"एक शब्द में जवाब दें: भारत की राजधानी?"}]}]}' \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["candidates"][0]["content"]["parts"][0]["text"].strip() if "candidates" in d else d.get("error", d))'

echo "== Vertex Live $LIVE_MODEL ($REGION) as $SA"
(cd "$REPO_ROOT/server" && SMOKE_TOKEN="$token" uv run --frozen python - "$PROJECT" "$REGION" "$LIVE_MODEL" <<'PY'
import asyncio, os, sys
from google import genai
from google.genai import types
from google.oauth2.credentials import Credentials

project, location, model = sys.argv[1:4]

async def main() -> None:
    client = genai.Client(vertexai=True, project=project, location=location,
                          credentials=Credentials(os.environ["SMOKE_TOKEN"]))
    config = types.LiveConnectConfig(response_modalities=["AUDIO"], output_audio_transcription={})
    async with client.aio.live.connect(model=model, config=config) as s:
        await s.send_client_content(
            turns=types.Content(role="user", parts=[types.Part(text="नमस्ते, एक छोटे वाक्य में जवाब दो।")]),
            turn_complete=True,
        )
        audio, text = 0, ""
        async for m in s.receive():
            sc = m.server_content
            if sc and sc.model_turn:
                audio += sum(len(p.inline_data.data) for p in sc.model_turn.parts if p.inline_data)
            if sc and sc.output_transcription and sc.output_transcription.text:
                text += sc.output_transcription.text
            if sc and sc.turn_complete:
                break
    print(f"ok, {audio} audio bytes: {text.strip()}")

asyncio.run(asyncio.wait_for(main(), 60))
PY
)

echo "== Secret admin-token as $SA"
curl -sS -H "Authorization: Bearer $token" \
  "https://secretmanager.googleapis.com/v1/projects/${PROJECT}/secrets/admin-token/versions/latest:access" \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print("ok, readable" if "payload" in d else d.get("error", d))'
