#!/usr/bin/env bash
# One-time bootstrap before the first `terraform init` (Part B1). Safe to re-run.
set -euo pipefail

PROJECT="${PROJECT:-sarathi-516213}"
REGION="${REGION:-us-central1}"
STATE_BUCKET="gs://${PROJECT}-tfstate"

gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com \
  iam.googleapis.com storage.googleapis.com --project "$PROJECT"

if ! gcloud storage buckets describe "$STATE_BUCKET" --project "$PROJECT" >/dev/null 2>&1; then
  gcloud storage buckets create "$STATE_BUCKET" --project "$PROJECT" --location "$REGION" \
    --uniform-bucket-level-access --public-access-prevention
fi
gcloud storage buckets update "$STATE_BUCKET" --versioning

echo "Next: cd infra/terraform && terraform init && terraform plan -out=tfplan"
