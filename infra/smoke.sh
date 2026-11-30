#!/usr/bin/env bash
# Checks the runtime identity: as sarathi-api, call Vertex Gemini and read a secret (ticket 08).
set -euo pipefail

PROJECT="${PROJECT:-sarathi-516213}"
REGION="${REGION:-us-central1}"
MODEL="${MODEL:-gemini-3.8-flash}"
SA="sarathi-api@${PROJECT}.iam.gserviceaccount.com"

token="$(gcloud auth print-access-token --impersonate-service-account="$SA" 2>/dev/null)"

echo "== Vertex $MODEL as $SA"
curl -sS -X POST -H "Authorization: Bearer $token" -H "Content-Type: application/json" \
  "https://${REGION}-aiplatform.googleapis.com/v1/projects/${PROJECT}/locations/${REGION}/publishers/google/models/${MODEL}:generateContent" \
  -d '{"contents":[{"role":"user","parts":[{"text":"एक शब्द में जवाब दें: भारत की राजधानी?"}]}]}' \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["candidates"][0]["content"]["parts"][0]["text"].strip() if "candidates" in d else d.get("error", d))'

echo "== Secret admin-token as $SA"
curl -sS -H "Authorization: Bearer $token" \
  "https://secretmanager.googleapis.com/v1/projects/${PROJECT}/secrets/admin-token/versions/latest:access" \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print("ok, readable" if "payload" in d else d.get("error", d))'
