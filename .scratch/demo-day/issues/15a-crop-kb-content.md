# 15a: Crop KB content

**What to build:** the curated Crop KB for **soybean and wheat**, about 12–20 Problems in total: the most common diseases, pests and deficiencies in Malwa (MP). Each Problem is one YAML file under `server/sarathi/content/crop_kb/<crop>/`, following a schema you define in `crop_kb/SCHEMA.md`:

- id; `names{hi,en}` and the scientific name; crop stages;
- key visible symptoms;
- look-alikes, and how to tell them apart;
- Remedies:
  - chemical options with generic name, CIB&RC registration status for this crop–pest pair, dose per acre and per litre, timing, pre-harvest interval and PPE;
  - an organic/IPM option;
  - when to Escalate;
- sources (ICAR-IISR Indore, IIWBR, KVK, state agriculture department URLs).

Also collect 15–20 labelled photos (licence noted) into `evals/crop_photos/` with `labels.yaml`.

This is research and content work, not code. Use the `research` skill. Cite primary sources. Leave a field empty rather than guess, and flag it.

**Blocked by:** None (can start immediately)

**Status:** in-review

**Owns:** `server/sarathi/content/crop_kb/`, `evals/crop_photos/`

**Refs:** PRD C-1, C-3, C-4, C-5, C-8, NF-14, NF-20; HLD §12

- [x] ≥ 12 Problems across soybean and wheat, each with ≥ 1 primary source URL
- [x] Every chemical Remedy names a generic product whose registration for that crop–pest pair is cited (CIB&RC or ICAR); anything unverified is marked `verified: false`
- [x] Every Problem has an organic/IPM option or an explicit "none known"
- [x] A schema validation test passes over all files
- [ ] ≥ 15 photos with labels and licence or source; at least 2 "unclear / low confidence" cases
- [x] Comments list what needs an agronomist's review before the pilot (NF-14)

## Comments

### What was built

- `server/sarathi/content/crop_kb/SCHEMA.md` and 15 Problems: 8 soybean (yellow mosaic, charcoal rot, anthracnose/pod blight, rust, girdle beetle, stem fly, green semilooper, tobacco caterpillar) and 7 wheat (yellow, brown and black rust, termites, aphid, loose smut, zinc deficiency).
- Registration was checked against the CIB&RC "Major Uses of Pesticides" lists as on 30.09.2026 (insecticides, fungicides, bio-insecticides, bio-fungicides), downloaded from ppqs.gov.in. Per-acre doses are CIB&RC per-hectare values divided by 2.471; `dose_basis` says so on each remedy. Crop stages, symptoms, thresholds and IPM options come mainly from the ICAR-NIPHM soybean and wheat IPM packages, the ICAR Kharif Agro-Advisory 2025 and the DPPQS yellow rust advisory.
- `server/tests/unit/test_crop_kb_schema.py` (139 tests with the rest of the suite): required fields, enums, Devanagari names, look-alike ids exist, at least one primary source, `verified: false` carries flags, and every null dose field is listed in `gaps` (and the reverse).
- `evals/crop_photos/labels.yaml`: 18 candidate photos (all Wikimedia Commons, licence stated), 7 of them marked unclear / low confidence, plus a list of 8 Problems with no candidate. **No image was downloaded.** The labels come from Commons titles and descriptions, not from viewing the pictures. Downloading, viewing and an agronomist's label check are left for a human, so the photo acceptance box stays unticked.
- Adds `pyyaml` to `server/pyproject.toml` and `uv.lock`.

### Counts

41 chemical remedies: 37 `verified: true`, 4 `verified: false`.

### `verified: false` items

1. `soybean_anthracnose_pod_blight`: carboxin + thiram seed treatment. NIPHM recommends it for anthracnose, but the CIB&RC row names only collar rot, charcoal rot and seedling diseases.
2. `wheat_aphid`: quinalphos 25 EC. The CIB&RC waiting period for wheat aphid is blank, so `phi_days` is a gap.
3. `wheat_zinc_deficiency`: zinc sulphate soil application (25 kg/ha) and 0.5% foliar spray. Not a pesticide, so no CIB&RC row. The rates were seen only in search-result summaries of ICAR journal trials, not in a full ICAR-IIWBR or state package of practice. Foliar waiting period is a gap.

### Needs an agronomist's review before the pilot (NF-14)

- Everything is `review.status: draft`. Each file has `review.flags`; the main ones are below.
- **Repeat-spray intervals and maximum number of sprays** are not in the CIB&RC list for most foliar remedies. They are noted in `flags` and not guessed.
- **Conflicts between sources**, resolved in favour of CIB&RC: thiamethoxam 30 FS seed treatment for soybean stem fly (CIB&RC 6 ml/kg vs ICAR Kharif advisory and NIPHM 10 ml/kg); wheat termite thiamethoxam (NIPHM "1.32 kg per 40 kg seed" vs CIB&RC 1 g a.i. = 3.3 ml/kg); propiconazole per-litre figure (CIB&RC 0.67 ml/L in 750 L/ha vs IIWBR press 1 ml/L).
- **Triazophos** is recommended by NIPHM for girdle beetle but was not found in the 2026 CIB&RC list. It is excluded. The NSRI-Indore advisory for whitefly (thiamethoxam + lambda-cyhalothrin, beta-cyfluthrin + imidacloprid) was only found in trade press, and CIB&RC lists those products for stem fly and girdle beetle, not whitefly; not used for yellow mosaic.
- **Chlorpyrifos 20 EC seed treatment for wheat termite** is registered per CIB&RC but under regulatory review elsewhere; agronomist to decide whether to keep it.
- **Relevance to Malwa:** yellow rust is mainly a northern-plains disease; soybean rust is occasional in MP. Check how common each is and whether to keep them.
- **Charcoal rot:** seed treatment protects seedlings only; there is no curative spray. Symptom wording on microsclerotia is from university extension pages seen via search.
- **Symptoms, look-alikes and Hindi aliases** are standard descriptions and farmer terms, not copied from a single cited page. Confirm local usage of the Hindi names.
- **IISR Indore FAQ** (`iisrindore.icar.gov.in`) did not resolve from the research machine, so it was cited from a search snippet only.
- Not researched: Bihar hairy caterpillar (the DPPQS advisory PDF is a scan), blue beetle, Rhizoctonia aerial blight, bacterial pustule, collar rot, powdery mildew and Karnal bunt. Add if the pilot area needs them.
- Outside the owned paths: `server/tests/unit/test_crop_kb_schema.py` (the schema-test AC needs it) and `pyyaml` in `server/pyproject.toml`/`uv.lock`.
- For ticket 15: `symptoms`, `timing` and `ppe` are English only. They are fine as model context, but must not be shown on a `hi` Card as-is (NF-24); add `hi` text or render from `names.hi` plus localised labels.
