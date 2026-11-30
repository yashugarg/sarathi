resource "google_service_account" "api" {
  account_id   = "sarathi-api"
  display_name = "sarathi-api (Cloud Run runtime)"
}

resource "google_service_account" "scheduler_invoker" {
  account_id   = "scheduler-invoker"
  display_name = "Cloud Scheduler -> /internal/jobs"
}

locals {
  api_project_roles = [
    "roles/aiplatform.user",
    "roles/cloudtrace.agent",
    "roles/datastore.user",
    "roles/firebaseauth.admin", # custom claim farmer_id (HLD §16)
    "roles/firebasecloudmessaging.admin",
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
  ]
}

resource "google_project_iam_member" "api" {
  for_each = toset(local.api_project_roles)
  project  = var.project_id
  role     = each.value
  member   = google_service_account.api.member
}

# Bucket- and secret-scoped grants live next to their resources (storage.tf, secrets.tf).

resource "google_service_account_iam_member" "developers_impersonate_api" {
  for_each           = toset(var.developers)
  service_account_id = google_service_account.api.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = each.value
}
