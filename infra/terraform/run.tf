resource "google_cloud_run_v2_service" "api" {
  name                = "sarathi-api"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account                  = google_service_account.api.email
    timeout                          = "3600s" # WS lifetime
    session_affinity                 = true
    max_instance_request_concurrency = 20

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = 3
    }

    containers {
      # Placeholder until the first `make deploy`; deploys own the image from then on.
      image = "us-docker.pkg.dev/cloudrun/container/hello"

      resources {
        limits = {
          cpu    = "1"
          memory = "1Gi"
        }
        cpu_idle          = false # CPU always allocated: live audio streams between requests
        startup_cpu_boost = true
      }

      dynamic "env" {
        for_each = merge(var.app_env, {
          GCP_PROJECT               = var.project_id
          GCP_LOCATION              = var.region
          GOOGLE_CLOUD_PROJECT      = var.project_id
          GOOGLE_CLOUD_LOCATION     = var.region
          GOOGLE_GENAI_USE_VERTEXAI = "TRUE"
          SERVICE_URL               = local.service_url
        })
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = var.secret_env
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.this[env.value].secret_id
              version = "latest"
            }
          }
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
      client,
      client_version,
    ]
  }

  depends_on = [
    google_project_service.apis,
    google_secret_manager_secret_iam_member.api,
    google_secret_manager_secret_version.admin_token,
  ]
}

# Public invoker: the app authenticates with Firebase ID tokens; /internal and /admin check their own credentials (HLD §16).
resource "google_cloud_run_v2_service_iam_member" "public" {
  name     = google_cloud_run_v2_service.api.name
  location = var.region
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "scheduler" {
  name     = google_cloud_run_v2_service.api.name
  location = var.region
  role     = "roles/run.invoker"
  member   = google_service_account.scheduler_invoker.member
}
