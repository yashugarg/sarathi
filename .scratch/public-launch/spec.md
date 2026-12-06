# Public launch

After Demo Day the repo is public and the release APK is on GitHub Releases. Anyone with the APK can sign in anonymously and open a Live session on our Vertex bill. This feature puts limits on voice sessions and closes the other gaps a public app needs.

Scope:

- Voice session limits per uid, per session and per instance (ticket 01).
- App and API hardening: App Check, API key restrictions, the Auth SMS region (follow-ups in ticket 01).
- Repo and release hygiene once the repo is public: GitHub security settings and a signed release build in CI (follow-ups in ticket 01).

Out of scope: billing, quotas per paid plan, and a web or iOS client.
