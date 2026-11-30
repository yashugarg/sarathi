resource "google_storage_bucket" "media" {
  name                        = "${var.project_id}-media"
  location                    = upper(var.region)
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  lifecycle_rule {
    condition {
      age            = 30
      matches_prefix = ["uploads/"]
    }
    action {
      type = "Delete"
    }
  }
}

resource "google_firebase_storage_bucket" "media" {
  provider  = google-beta
  bucket_id = google_storage_bucket.media.name

  depends_on = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "api_media" {
  bucket = google_storage_bucket.media.name
  role   = "roles/storage.objectAdmin"
  member = google_service_account.api.member
}
