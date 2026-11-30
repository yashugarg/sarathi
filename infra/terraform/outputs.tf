output "service_url" {
  value = local.service_url
}

output "api_service_account" {
  value = google_service_account.api.email
}

output "scheduler_invoker" {
  value = google_service_account.scheduler_invoker.email
}

output "media_bucket" {
  value = google_storage_bucket.media.name
}

output "image_repo" {
  value = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.sarathi.repository_id}"
}

output "build_service_account" {
  value = google_service_account.build.email
}

output "build_bucket" {
  value = google_storage_bucket.build.name
}
