# Crop KB: provenance and review status

The crop doctor's only source of remedies (CLAUDE.md invariant 6, PRD C-4). The file format and editing rules are in [`SCHEMA.md`](SCHEMA.md); `server/tests/unit/test_crop_kb_schema.py` enforces them.

**Status: draft.** Every entry has `review.status: draft`. An agronomist must sign off before the pilot (PRD NF-14). Each file's `review.flags` lists its open questions; the main ones are below.

## Contents

15 Problems, 41 chemical remedies (37 `verified: true`, 4 `verified: false`).

- **Soybean (8):** yellow mosaic, charcoal rot, anthracnose / pod blight, rust, girdle beetle, stem fly, green semilooper, tobacco caterpillar.
- **Wheat (7):** yellow, brown and black rust, termite, aphid, loose smut, zinc deficiency.

## Sources

- **Registration:** the CIB&RC "Major Uses of Pesticides" lists as on 30.09.2026 (insecticides, fungicides, bio-insecticides, bio-fungicides), from ppqs.gov.in. A chemical remedy is `verified: true` only if its crop-pest pair is on that list.
- **Doses:** CIB&RC per-hectare values divided by 2.471 for per acre; each remedy's `dose_basis` says so. The product label always wins.
- **Stages, symptoms, thresholds and IPM options:** mainly the ICAR-NIPHM soybean and wheat IPM packages, the ICAR Kharif Agro-Advisory 2025 and the DPPQS yellow rust advisory.
- **Symptoms, look-alikes and Hindi aliases** are standard descriptions and farmer terms, not copied from one cited page.
- **Hindi text:** soybean `*_hi` fields were drafted by Claude and need a native speaker's check. Wheat has no `*_hi` remedy text yet, so those fields are left off Hindi cards (`symptoms`, `timing` and `ppe` in English are used only as model context).

## `verified: false` remedies

1. `soybean_anthracnose_pod_blight`: carboxin + thiram seed treatment. NIPHM recommends it for anthracnose, but the CIB&RC row names only collar rot, charcoal rot and seedling diseases.
2. `wheat_aphid`: quinalphos 25 EC. The CIB&RC waiting period for wheat aphid is blank, so `phi_days` is a gap.
3. `wheat_zinc_deficiency`: zinc sulphate soil application (25 kg/ha) and 0.5% foliar spray. Not a pesticide, so there is no CIB&RC row. The rates were seen only in search-result summaries of ICAR journal trials, not in a full ICAR-IIWBR or state package of practice. The foliar waiting period is a gap.

The runtime never speaks a `verified: false` chemical remedy as a recommendation.

## For the agronomist

- **Repeat-spray intervals and maximum number of sprays** are not in the CIB&RC list for most foliar remedies. They are flagged, not guessed.
- **Conflicts between sources**, resolved in favour of CIB&RC:
  - thiamethoxam 30 FS seed treatment for soybean stem fly: CIB&RC 6 ml/kg vs the ICAR Kharif advisory and NIPHM 10 ml/kg;
  - thiamethoxam for wheat termite: NIPHM "1.32 kg per 40 kg seed" vs CIB&RC 1 g a.i. = 3.3 ml/kg;
  - propiconazole per litre: CIB&RC 0.67 ml/L in 750 L/ha vs the IIWBR press note's 1 ml/L.
- **Triazophos** is recommended by NIPHM for girdle beetle but is not in the 2026 CIB&RC list, so it is excluded. The NSRI-Indore whitefly advisory (thiamethoxam + lambda-cyhalothrin, beta-cyfluthrin + imidacloprid) was found only in trade press, and CIB&RC lists those products for stem fly and girdle beetle, not whitefly; it is not used for yellow mosaic.
- **Chlorpyrifos 20 EC seed treatment for wheat termite** is registered per CIB&RC but under regulatory review elsewhere. Keep it or drop it?
- **Relevance to Malwa:** yellow rust is mainly a northern-plains disease, and soybean rust is occasional in MP. Check how common each is and whether to keep them.
- **Charcoal rot:** seed treatment protects seedlings only; there is no curative spray. The microsclerotia wording comes from university extension pages seen via search.
- **Hindi names:** confirm local usage.
- The **IISR Indore FAQ** did not resolve from the research machine and is cited from a search snippet only.
- **Not covered:** Bihar hairy caterpillar, blue beetle, Rhizoctonia aerial blight, bacterial pustule, collar rot, powdery mildew, Karnal bunt. Add them if the pilot area needs them.

## Eval photos

`evals/crop_photos/labels.yaml` lists 18 candidate photos (Wikimedia Commons, licence stated), 7 of them marked unclear or low confidence, plus the Problems with no candidate. The labels come from Commons titles and descriptions; no image is committed. Downloading, viewing and an agronomist's label check are still to do (see `evals/README.md`).
