locals {
  jobs = {
    mandi-ingest-morning = { schedule = "15 5 * * *", path = "/internal/jobs/mandi-ingest" }
    mandi-ingest-evening = { schedule = "30 20 * * *", path = "/internal/jobs/mandi-ingest" }
    briefing             = { schedule = "55 5 * * *", path = "/internal/jobs/briefing" }
  }
}

resource "google_cloud_scheduler_job" "this" {
  for_each  = local.jobs
  name      = each.key
  region    = var.region
  schedule  = each.value.schedule
  time_zone = "Asia/Kolkata"
  paused    = var.jobs_paused

  attempt_deadline = "600s"
  retry_config {
    retry_count = 1
  }

  http_target {
    http_method = "POST"
    uri         = "${local.service_url}${each.value.path}"
    oidc_token {
      service_account_email = google_service_account.scheduler_invoker.email
      audience              = local.service_url # /internal/* checks aud and email (HLD §16)
    }
  }

  depends_on = [google_project_service.apis]
}
