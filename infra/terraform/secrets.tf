# Values for datagov-api-key and weather-api-key are added with `gcloud secrets versions add`, never in Terraform.
locals {
  secret_ids = ["admin-token", "datagov-api-key", "weather-api-key"]
}

resource "google_secret_manager_secret" "this" {
  for_each  = toset(local.secret_ids)
  secret_id = each.value

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "random_password" "admin_token" {
  length  = 40
  special = false
}

resource "google_secret_manager_secret_version" "admin_token" {
  secret      = google_secret_manager_secret.this["admin-token"].id
  secret_data = random_password.admin_token.result
}

resource "google_secret_manager_secret_iam_member" "api" {
  for_each  = google_secret_manager_secret.this
  secret_id = each.value.id
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.api.member
}
