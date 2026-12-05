import 'package:flutter/services.dart' show appFlavor;

/// sarathi-api on Cloud Run (`terraform output service_url` in infra/terraform).
const demoApiBaseUrl = 'https://sarathi-api-330634260595.us-central1.run.app';

/// dev reaches a local server through `adb reverse tcp:8080 tcp:8080`.
const devApiBaseUrl = 'http://localhost:8080';

/// Base URL of sarathi-api for the current `--flavor`; dev when none is set (tests).
String get apiBaseUrl => appFlavor == 'demo' ? demoApiBaseUrl : devApiBaseUrl;

/// Bucket for crop photos and Briefing MP3s (not the default google-services.json bucket).
const mediaBucket = 'gs://sarathi-516213-media';
