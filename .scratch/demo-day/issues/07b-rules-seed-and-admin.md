# 07b: Rules, demo seed and admin routes

**What to build:**

- Firestore and Storage security rules, plus rules tests in the emulator;
- the composite indexes, plus a `fieldOverrides` TTL on `drafts.expires_at` (Terraform doesn't manage indexes or TTL);
- the demo farmer seed (`seed/demo_farmer.yaml`): Ramesh ji, 2 Plots, Ramu (Daily), Shyam (Yearly ₹60,000), Geeta (Per-unit), one Dealer with Udhaar, ~4 weeks of Entries, a completed Kharif 2026 soybean Sale (D-5), and one open crop follow-up;
- the loader (`seed/load.py`), with `POST /admin/demo/reset` and `POST /admin/demo/bind` (admin token, which sets the `farmer_id` custom claim);
- the auth dependencies for `/internal/*` (verify the Google OIDC token: audience = service URL, email = the `scheduler-invoker` service account) and `/admin/*` (constant-time token compare) (HLD §16).

Split from the old ticket 07 on 2 Dec. Rules, indexes, seed YAML and the auth dependencies can start as soon as 03 is merged; the loader writes through 07a's repositories, so **rebase on 07a before merging**.

**Blocked by:** 03 (start); 07a (merge)

**Status:** ready-for-agent

**Owns:** `server/sarathi/admin/` (including `admin/auth.py` with the `/internal/*` and `/admin/*` dependencies), `seed/demo_farmer.yaml`, `seed/load.py`, `infra/firestore.rules`, `infra/storage.rules`, `infra/firestore.indexes.json`

**Refs:** HLD §9, §16, §19; NF-6. Root `firebase.json` already points at the three `infra/` files. After merge, Yashu's main session runs `firebase deploy --only firestore,storage` and loads the seed into the real project; that unblocks ticket 20 on real data. `/internal/*` OIDC audience = `settings.service_url` (Cloud Run sets `SERVICE_URL`).

- [ ] Rules tests: a farmer reads only their own tree; any client write is denied; prices are readable by signed-in users
- [ ] `reset` restores the seed exactly (a test compares a projection snapshot to literals); `bind` sets the claim
- [ ] `/internal/*` with no token, a wrong audience or a wrong service account → 401; `/admin/*` with a wrong token → 401 (negative tests)
- [ ] The seed's Party names, amounts and dates match the PRD §8 script and `evals/*.yaml` (23a)
