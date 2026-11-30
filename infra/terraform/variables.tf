variable "project_id" {
  type    = string
  default = "sarathi-516213"
}

variable "region" {
  type    = string
  default = "us-central1" # ADR-0006
}

variable "min_instances" {
  description = "0 while developing; 1 from the evening of 5 Dec (HLD §17)."
  type        = number
  default     = 0
}

variable "app_env" {
  description = "Plain env vars for sarathi-api (HLD §17 Config)."
  type        = map(string)
}

variable "secret_env" {
  description = "Env var name -> Secret Manager secret id. Add a secret here only once it has a version, or the revision fails to start."
  type        = map(string)
  default     = {}
}

variable "jobs_paused" {
  description = "Keep scheduler jobs paused until their /internal/jobs endpoints ship (tickets 11, 16)."
  type        = bool
  default     = true
}

variable "developers" {
  description = "Principals allowed to impersonate sarathi-api."
  type        = list(string)
  default     = []
}
