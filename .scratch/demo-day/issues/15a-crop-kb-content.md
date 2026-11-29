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

**Status:** ready-for-agent

**Owns:** `server/sarathi/content/crop_kb/`, `evals/crop_photos/`

**Refs:** PRD C-1, C-3, C-4, C-5, C-8, NF-14, NF-20; HLD §12

- [ ] ≥ 12 Problems across soybean and wheat, each with ≥ 1 primary source URL
- [ ] Every chemical Remedy names a generic product whose registration for that crop–pest pair is cited (CIB&RC or ICAR); anything unverified is marked `verified: false`
- [ ] Every Problem has an organic/IPM option or an explicit "none known"
- [ ] A schema validation test passes over all files
- [ ] ≥ 15 photos with labels and licence or source; at least 2 "unclear / low confidence" cases
- [ ] Comments list what needs an agronomist's review before the pilot (NF-14)
