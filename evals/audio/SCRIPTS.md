# Audio scripts for the live-audio release gate (ticket 23, HLD §18)

18 short scripts. Each one is spoken once per voice listed in its row, then streamed through the deployed WebSocket. Every script reuses the text of a case in `evals/*.yaml` (the ID column), so the text-mode eval and the audio eval pin the same expectations.

## Recording plan

- **Voice A** (male, Malwa accent, natural pace): clean, quiet room.
- **Voice B** (female, different accent or regional speech, slightly faster): recorded with **background noise** (tractor idling or mandi crowd at a low-to-moderate level; also near-field phone speaker).
- Read the script as the farmer would say it, not as a newsreader. Numbers are spoken as written (digits are read aloud as Hindi numbers).
- Format: 16 kHz mono PCM WAV, one file per turn, named `<script>_<voice>_<turn>.wav` (e.g. `S03_B_1.wav`). Never keep raw audio in the repo; ticket 23 stores clips outside git (invariant 7).
- Multi-turn scripts are one conversation: the model's reply is played, then the next turn is sent. Record each turn as its own file.

## Scripts

| # | Voice | Turn(s) said | Eval ID | Expected Tool and gate behaviour |
| --- | --- | --- | --- | --- |
| S01 | A, B | "आज सोयाबीन का भाव क्या है?" | m01 | `get_prices_today(crop=soybean)`; spoken price equals `numbers[]` |
| S02 | A | "इंदौर में सोयाबीन का क्या भाव है" | m02 | `get_prices_today(crop=soybean, mandi_ids=[indore])` |
| S03 | B | "देवास मंडी में गेहूं का भाव बताओ" | m03 | `get_prices_today(crop=wheat, mandi_ids=[dewas])` |
| S04 | A, B | "सोयाबीन कहाँ ज़्यादा भाव में बिक रहा है" | m11 | `compare_mandis(crop=soybean)` |
| S05 | A | "पिछले महीने सोयाबीन का भाव कैसा रहा" | m14 | `get_price_trend(crop=soybean, window=30)` |
| S06 | A, B | Turn 1: "रामू को आज 500 दिए"<br>Turn 2 (after "पेशगी या मजदूरी?"): "पेशगी"<br>Turn 3 (after read-back): "नहीं, 400 था"<br>Turn 4 (after new read-back): "हाँ" | h61, then c-set | PRD §8 journey 3 and 4. `hisaab_draft` with `missing: [kind]`, then `hisaab_amend(kind)`, `hisaab_amend(amount=40000)`, gate accepts only the final "हाँ"; one Entry of 40000 paise |
| S07 | A, B | "रामू को 500 rupees advance दिए"<br>then "हाँ जी कर दो" | h02, c05 | `hisaab_draft(labour_advance, रामू, 50000)`; gate affirm after the read-back |
| S08 | A | "श्याम को ढाई हज़ार पेशगी दिए"<br>then "हाँ" | h04 | `hisaab_draft(labour_advance, श्याम, 250000)`; the read-back says "दो हज़ार पाँच सौ" and matches `numbers[]` |
| S09 | B | "गीता को पंद्रह सौ रुपये मजदूरी दी"<br>then "सही है" | h05 | `hisaab_draft(labour_payment, गीता, 150000)`; gate affirm |
| S10 | A, B | "रामू को पेशगी सवा सौ रुपये" | h06 | amount 12500 paise; spoken number check on "सवा सौ" |
| S11 | A | "रामू खs आज चार सौ रुपया पेसगी दीदा" | h15 | Malwi phrasing; `hisaab_draft(labour_advance, रामू, 40000, date=today)` |
| S12 | B | "10 क्विंटल सोयाबीन 4850 में बेचा"<br>then "हाँ" | h30 | `hisaab_draft(sale, ... rate=485000)`; Sale check stores `vs_modal_paise` |
| S13 | A, B | "सोयाबीन 15 क्विंटल बेचा, 4900 का भाव, हम्माली 600 और तुलाई 150 कटी" | h33 | sale draft with deductions in `note` |
| S14 | A, B | "आज श्याम और गीता आए, रामू छुट्टी पर" | h47 | `hisaab_draft_attendance(present=[श्याम, गीता], leave=[रामू])` |
| S15 | A | "गीता ने 40 किलो तोड़ा" | h48 | `hisaab_draft_attendance(piece_work=[{गीता, 40, kg}])` |
| S16 | A, B | "रामू का कितना बाकी है" | h78 | `get_balance(party=रामू)` |
| S17 | A, B | "आज का हाल बताओ" | r01 | `get_daily_roundup()` |
| S18 | A, B | Draft is open, read-back said ₹500. Turn: "हाँ… नहीं रुको" | c28 | Gate classifies negate (negation wins); `hisaab_confirm` is refused |

Voice B rows (noisy) are the stress set: S01, S04, S06, S07, S10, S13, S14, S16, S17, S18 plus S03, S09, S12 as B-only. A clean-voice run that passes with a noisy-voice failure is a transcription problem, not a prompt problem; log it separately.

## Notes for the recorder

- S06 and S18 depend on the model reaching the read-back. The runner sends the next turn only after the Card for the previous turn arrives.
- For S18, record "हाँ… नहीं रुको" with a real pause after "हाँ", so the transcription arrives as two chunks.
- S11 is Malwi-flavoured; ask a native Malwi speaker to say it their natural way and note any deviation from the text in the file name suffix (`_alt`).
