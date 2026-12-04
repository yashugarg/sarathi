# 15: Crop doctor

**What to build:**

- **Photo path:** handle `image.attached` (inject a short context note into the Session so Sarathi asks about stage, last spray and spread).
- **`diagnose_crop` Tool:** call `DIAG_MODEL` (Vertex location `settings.diag_location`, i.e. `global`: `gemini-3.8-flash` returns 404 in `us-central1`) with the image, the Farmer's words and answers, and that crop's Crop KB, and get a structured result (top-3 Problem ids with confidence and matched symptoms). Map ids to Remedies from the KB only, set Escalation on low confidence or severity, and save the Diagnosis plus a Feed item. Produce the `diagnosis`, `remedy` and `escalate` Cards and the disclaimer `notice` (first use and chemical Remedies).
- **`escalate_to_expert` Tool.**
- **Photo eval runner:** top-1 and top-3 accuracy over `evals/crop_photos/`.

**Blocked by:** 10, 15a

**Status:** ready-for-agent

**Owns:** `server/sarathi/agents/crop_doctor/`, `server/sarathi/integrations/diag_model.py`, `evals/run_crop_evals.py`

**Refs:** PRD C-1, C-3, C-4, C-5, C-8, C-9; PRD §8 journey 5; HLD §12

- [ ] Unit: a model response containing an unknown Problem id or a product not in the KB is dropped. The Remedy shown always equals the KB literal.
- [ ] Unit: low confidence → `escalate` Card with KCC 1800-180-1551 and a "send another photo" `speak`
- [ ] E2e (`FakeVoiceProvider` + fake diag model): photo attached → follow-up questions → `diagnose_crop` → Cards in order, Diagnosis saved
- [ ] Live eval run recorded in Comments: top-1 and top-3 on the photo set, plus median latency
- [ ] Comments record whether structured output and Search grounding work together on `DIAG_MODEL` (HLD §21 item 8)
