min_instances = 1
jobs_paused   = true

app_env = {
  ENV            = "demo"
  TZ             = "Asia/Kolkata"
  LIVE_MODEL     = "gemini-3.8-live" # D-1: swap for the GA native-audio model if Vertex refuses it
  DIAG_MODEL     = "gemini-3.8-flash"
  LIVE_VOICE     = "Despina"
  TTS_VOICE      = "hi-IN-Chirp3-HD-Despina" # read but unused (HLD §17)
  MANDI_SOURCE   = "snapshot"
  DEMO_FARMER_ID = "demo_ramesh"
}

secret_env = {
  ADMIN_TOKEN = "admin-token"
  DATAGOV_API_KEY = "datagov-api-key"
}

# `developers` (principals that may impersonate sarathi-api) lives in the untracked
# developers.auto.tfvars. Copy developers.auto.tfvars.example to start.
