#!/usr/bin/env bash
# Build server/ with Cloud Build and roll it out to Cloud Run (HLD §17). Usage: make deploy
set -euo pipefail

PROJECT="${PROJECT:-sarathi-516213}"
REGION="${REGION:-us-central1}"
SERVICE=sarathi-api
REPO_ROOT="$(git rev-parse --show-toplevel)"

branch="$(git -C "$REPO_ROOT" rev-parse --abbrev-ref HEAD)"
tag="$(git -C "$REPO_ROOT" rev-parse --short HEAD)"
if [[ -n "$(git -C "$REPO_ROOT" status --porcelain -- server seed)" ]]; then
  tag="${tag}-dirty-$(date +%H%M%S)"
fi
if [[ "$branch" != "main" ]]; then
  echo "warning: deploying from '$branch', not main (B5)" >&2
fi

image="${REGION}-docker.pkg.dev/${PROJECT}/sarathi/${SERVICE}:${tag}"

# A dedicated build account and bucket; the default compute SA has no roles here (infra/terraform/build.tf).
# The image needs <repo>/seed at /app/seed (demo farmer for sample-farm, mandi snapshot fallback),
# but the build context is server/: stage a copy there for the build and remove it afterwards.
[[ -f "$REPO_ROOT/seed/demo_farmer.yaml" ]] || { echo "missing $REPO_ROOT/seed/demo_farmer.yaml" >&2; exit 1; }
trap 'rm -rf "$REPO_ROOT/server/seed"' EXIT
rm -rf "$REPO_ROOT/server/seed"
cp -R "$REPO_ROOT/seed" "$REPO_ROOT/server/seed"

gcloud builds submit "$REPO_ROOT/server" \
  --project "$PROJECT" --region "$REGION" --tag "$image" \
  --service-account "projects/${PROJECT}/serviceAccounts/cloud-build@${PROJECT}.iam.gserviceaccount.com" \
  --gcs-source-staging-dir "gs://${PROJECT}-build/source" \
  --gcs-log-dir "gs://${PROJECT}-build/logs"

# Only the image changes; every other setting is owned by Terraform (run.tf).
gcloud run deploy "$SERVICE" --project "$PROJECT" --region "$REGION" --image "$image" --quiet

url="https://${SERVICE}-$(gcloud projects describe "$PROJECT" --format='value(projectNumber)').${REGION}.run.app"
curl -fsS "$url/health" && echo "  <- $url ($tag)"
