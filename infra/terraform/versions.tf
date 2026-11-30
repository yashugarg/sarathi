terraform {
  required_version = ">= 1.9"

  backend "gcs" {
    bucket = "sarathi-516213-tfstate"
    prefix = "demo"
  }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 7.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
}

data "google_project" "this" {}

locals {
  # Cloud Run's deterministic URL, known before the service exists; it is also the OIDC audience for /internal/*.
  service_url = "https://sarathi-api-${data.google_project.this.number}.${var.region}.run.app"
}
