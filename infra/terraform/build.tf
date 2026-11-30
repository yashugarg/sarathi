# Builds run as their own account: the default compute SA has no roles in this project.
resource "google_service_account" "build" {
  account_id   = "cloud-build"
  display_name = "Cloud Build for make deploy"
}

resource "google_storage_bucket" "build" {
  name                        = "${var.project_id}-build"
  location                    = upper(var.region)
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  lifecycle_rule {
    condition {
      age = 14
    }
    action {
      type = "Delete"
    }
  }
}

resource "google_storage_bucket_iam_member" "build" {
  bucket = google_storage_bucket.build.name
  role   = "roles/storage.admin" # Cloud Build also checks storage.buckets.get
  member = google_service_account.build.member
}

resource "google_artifact_registry_repository_iam_member" "build" {
  repository = google_artifact_registry_repository.sarathi.name
  location   = var.region
  role       = "roles/artifactregistry.writer"
  member     = google_service_account.build.member
}

resource "google_project_iam_member" "build_logs" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = google_service_account.build.member
}
