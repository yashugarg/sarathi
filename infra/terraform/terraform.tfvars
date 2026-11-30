min_instances = 0
jobs_paused   = true

app_env = {
  ENV            = "demo"
  TZ             = "Asia/Kolkata"
  LIVE_MODEL     = "gemini-3.8-live" # D-1: swap for the GA native-audio model if Vertex refuses it
  DIAG_MODEL     = "gemini-3.8-flash"
  LIVE_VOICE     = "Despina"
  TTS_VOICE      = "hi-IN-Chirp3-HD-Despina" # ⚠ verify the voice exists (HLD §4)
  MANDI_SOURCE   = "snapshot"
  DEMO_FARMER_ID = "demo_ramesh"
}

secret_env = {
  ADMIN_TOKEN = "admin-token"
  # DATAGOV_API_KEY = "datagov-api-key"  # uncomment after the key's first version is added
}

# May impersonate sarathi-api for local dev against real Vertex and for infra/smoke.sh (HLD §17 Local dev).
developers = ["user:garg.y2001@gmail.com"]
