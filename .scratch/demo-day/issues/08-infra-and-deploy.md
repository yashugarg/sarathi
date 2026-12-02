# 08: Infra and deploy

**What to build:** Part B of `docs/IMPLEMENTATION_PLAN.md`:

- bootstrap the state bucket;
- Terraform for APIs, service accounts and IAM, Firestore (location per ADR-0006), the media bucket linked to Firebase Storage, secrets, Artifact Registry, the Cloud Run service, Scheduler jobs and the budget;
- `flutterfire configure`;
- `make deploy` (`infra/deploy.sh`: Cloud Build as the `cloud-build` SA, then `gcloud run deploy --image`), shipping ticket 01's server.

**Blocked by:** 01 (done). The Vertex smoke criterion waits on Part A12 (Gemini billing); the budget is made by hand by the billing owner (A13).

**Status:** in-progress (two criteria wait on humans: A12 billing for the Vertex smoke, and the hand-made budget)

**Owns:** `infra/terraform/`, `infra/{setup,deploy,smoke}.sh`, `firebase.json`, `.firebaserc`, the `deploy` target in `Makefile`

**Refs:** HLD §4, §17; `infra/CLAUDE.md`

- [x] `terraform plan` is clean after apply (no drift), including after a `make deploy`
- [x] `curl https://sarathi-api-330634260595.us-central1.run.app/health` → 200 (not `/healthz`: Cloud Run reserves paths ending in `z`)
- [ ] The Cloud Run service account can call Vertex (`infra/smoke.sh`) and read secrets; it has no project-wide Owner or Editor role. *Roles verified in `iam.tf`; the smoke run waits on A12 and a human running `infra/smoke.sh`.*
- [ ] Budget alerts at $50 and $100 exist. *Decided 30 Nov: made by hand by the billing owner, not in Terraform.*
- [x] `firebase_options.dart` generated for the `in.sarathi.app` Android app (Firebase app `1:330634260595:android:0ef4b16af8873d09703a06`)

## Comments

- 30 Nov: Terraform applied (state `gs://sarathi-516213-tfstate/demo`); `make deploy` ships `server/` and `/health` is live. Scheduler jobs are created **paused** (`jobs_paused`) until tickets 11 and 16 add their endpoints; Firestore indexes and the drafts TTL go in `infra/firestore.indexes.json` (ticket 07b), deployed with `firebase deploy --only firestore`.
- Left: run `infra/smoke.sh` after A12; add the data.gov.in key (`gcloud secrets versions add datagov-api-key --data-file=-`), then uncomment `DATAGOV_API_KEY` in `terraform.tfvars` and apply; budget by hand.
