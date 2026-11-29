# 08: Infra and deploy

**What to build:** Part B of `docs/IMPLEMENTATION_PLAN.md`:

- bootstrap the state bucket;
- Terraform for APIs, service accounts and IAM, Firestore (location per ADR-0006), the media bucket linked to Firebase Storage, secrets, Artifact Registry, the Cloud Run service, Scheduler jobs and the budget;
- `flutterfire configure`;
- `make deploy` (`gcloud run deploy --source server/`), shipping ticket 01's server.

**Blocked by:** 01. The Vertex smoke criterion also needs Part A12 (Gemini billing); the budget needs A13's billing-account access, or a budget made by hand.

**Status:** ready-for-human (main session with credentials; every apply needs an explicit OK)

**Owns:** `infra/terraform/`, `infra/setup.sh`, `infra/deploy.sh`, the `deploy` target in `Makefile`

**Refs:** HLD §4, §17; `infra/CLAUDE.md`

- [ ] `terraform plan` is clean after apply (no drift)
- [ ] `curl https://<run-url>/healthz` → 200
- [ ] The Cloud Run service account can call Vertex (smoke script) and read secrets; it has no project-wide Owner or Editor role
- [ ] Budget alerts at $50 and $100 exist
- [ ] `firebase_options.dart` generated for the `in.sarathi.app` Android app
