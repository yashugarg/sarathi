# Sarathi — Product Requirements Document

|             |                                                                                                                   |
| ----------- | ----------------------------------------------------------------------------------------------------------------- |
| **Status**  | Draft v0.1 — for implementation planning                                                                          |
| **Date**    | 27 Nov 2026                                                                                                       |
| **Owners**  | Rishi Patidar (team lead), Yashu Garg                                                                             |
| **Source**  | _Sarathi Idea Submission_ (Build with Google Gemini, YourStory × Google Cloud × H2S) + desk research (Appendix B) |
| **Tagline** | Farmers talk. Agents work. (किसान बोले, सारथी करे)                                                                |

> This document describes **what** we are building and **why**. It deliberately avoids prescribing architecture. The architecture slide in the submission is a placeholder; where this PRD mentions technology, it is either a stated product decision (Flutter, Android-first, Gemini-first) or an external constraint the implementation plan must respect.

---

## 1. Summary

Sarathi is a **voice-first farm assistant** for Indian smallholder farmers. The farmer speaks in Hindi (more Indian languages later), and a team of AI agents does the work: keeps the farm's books (_hisaab_), tracks mandi prices, diagnoses crop problems from a photo or a live video call, and proactively tells the farmer what matters each morning. Every answer comes back twice: as a short spoken reply, and as a clear visual on screen (cards, charts, ledgers, home-screen widgets).

We start with **Android (Flutter)**, **Hindi**, **Madhya Pradesh**, and **three crops (soybean, wheat, chana)**, using **Gemini Live** for real-time voice and video. The product must be built so the AI model and the mobile OS can be swapped later without rewriting product logic.

---

## 2. Problem

1. **Farm apps are built for literate, English-first users.** They are text-heavy, menu-driven and single-purpose (one app for prices, one for advice, one for accounts). 38.6% of women and 19.6% of men in MP aged 15+ are illiterate, and over half of Indian adults cannot send an email.
2. **Farmers don't keep books, so they don't know if a season made money.** Labour advances (_peshgi_), daily wages, dealer credit (_udhaar_), sharecropping (_batai_) splits and mandi deductions live in memory, diaries or nowhere. Disputes with labourers and dealers are common; season profit is a guess.
3. **Selling decisions are made blind.** Prices vary across nearby mandis and over days; in Oct 2025 soybean traded ~39% below MSP. Farmers rarely see price history or comparisons in a form they can use.
4. **Crop problems are diagnosed late or wrongly.** Expert help (KVK, Kisan Call Centre) is far away or slow; dealer advice is often biased toward selling product.
5. **Existing tools wait to be asked.** Nothing tells the farmer "today is a good day to sell at Indore" or "send a photo of plot 2, it's been 5 days since spraying".

---

## 3. Vision & North Star

### Vision

**Every Indian farmer has a capable assistant (a _sarathi_) they can simply talk to, which knows their farm, keeps their books, and acts on their behalf.**

### Product principles

1. **Voice in, insight out.** Speaking is the primary input. Reading is never required to complete a task; screens confirm and visualise.
2. **Agents, not a chatbot.** Agents take actions, remember context, and speak first when something matters.
3. **The farmer stays in control of money.** No money record is saved without an explicit "haan", and everything can be undone.
4. **Numbers are computed, never generated.** Balances, totals, profits and prices come from deterministic code and real data, never from the model's text.
5. **Honest when unsure.** When the agent is unsure, it asks one short question instead of guessing; for crop advice it shows uncertainty and escalates.
6. **Built for the real phone and the real network.** Low-end Android, shared phones, patchy 4G, small data budgets.
7. **One place.** Prices, books and crop health live together and feed a single morning briefing.
8. **Swappable foundations.** No product feature may depend on a specific model vendor or OS feature without an abstraction and a fallback.

### North Star Metric

**Weekly Active Working Farmers (WAWF):** the number of farmers who, in a given week, complete **≥3 successful voice actions** (a hisaab entry confirmed, a question answered without abandonment, a diagnosis completed, or a briefing listened to past 50%).

_Why this metric:_ it counts farmers who get real work done by voice, repeatedly. It rewards retention (the books create habit) and penalises demos that impress once. _Open: validate the "≥3" threshold during the pilot._

### Supporting metrics (input metrics)

| Area          | Metric                                                                               | Initial target (pilot)        |
| ------------- | ------------------------------------------------------------------------------------ | ----------------------------- |
| Voice quality | Voice task success rate (task completed without falling back to touch or abandoning) | ≥ 85%                         |
| Voice quality | Hisaab entry first-time accuracy (confirmed with no correction)                      | ≥ 90%                         |
| Voice quality | Median time from end of speech to first spoken reply                                 | ≤ 1.5 s                       |
| Habit         | D30 retention of onboarded farmers                                                   | ≥ 40%                         |
| Habit         | Morning briefing listen rate                                                         | ≥ 50% of active farmers       |
| Books         | Entries per active farmer per week                                                   | ≥ 5                           |
| Trust         | Undo/correction rate on money entries                                                | tracked; spikes investigated  |
| Crop          | Diagnoses rated "helpful" by farmer; % escalated to expert                           | tracked                       |
| Economics     | AI + infra cost per active farmer per month                                          | target to be set (see Q-ECON) |

---

## 4. Goals and Non-goals

### Goals

- **G1.** A Hindi-speaking farmer with low literacy can onboard and record a labour payment by voice in under 2 minutes on first use, with no help.
- **G2.** A farmer's complete season books (labour, inputs, sales, dues, profit) are maintained by voice and visible at a glance.
- **G3.** A farmer can show a sick crop over a live video call or a photo and get a likely cause, a safe remedy, and a follow-up.
- **G4.** A farmer knows today's best price for their crop across nearby mandis, with trend, without asking.
- **G5.** Sarathi reaches out first (morning briefing, follow-ups, alerts) in a way farmers find useful, not spammy.
- **G6.** Unit economics that can plausibly reach a sustainable cost per farmer at district scale.

### Non-goals (for now)

- Moving money (UPI payments, lending, insurance purchase). The ledger records money; it does not move it. (See RBI constraints in Appendix B.)
- Selling inputs or marketplace / e-commerce.
- iOS, web or feature-phone/IVR clients (keep the door open; don't build).
- Voice in languages other than Hindi for the prototype. The app UI ships in Hindi and English from P0, and regional languages must be addable without code changes (V-11, NF-24).
- Crops beyond soybean, wheat, chana for crop doctor and mandi in the prototype (hisaab is crop-agnostic from day one).
- Formal accounting (GST, double-entry, tax filing).
- Replacing agronomists. Crop doctor is triage plus guidance, with escalation.

---

## 5. Users

### Primary persona — Ramesh, owner-cultivator (Malwa, MP)

- 45, owns ~4 acres, plus 2 acres leased on _theka_. Grows soybean (Kharif), wheat and chana (Rabi).
- Studied to class 5; reads Hindi slowly; speaks Hindi plus the local dialect (Malwi). Comfortable with WhatsApp voice notes and YouTube, not with forms.
- Android phone (~₹8–10k, 3–4 GB RAM), often shared with his son. Patchy 4G in the field, Wi-Fi never.
- Employs 2–3 labourers seasonally (daily wage + advances), buys inputs on credit from one dealer, sells at Indore/Dewas mandi.
- **Jobs to be done:** "Tell me how much I owe Ramu." "Did this season make money?" "Where should I sell tomorrow?" "Why are the leaves yellow?"

### Secondary personas

- **Young family member (18–30)**: the most digitally fluent person in the household; often does setup and the first few uses. Must not become the only one who can use the app.
- **Sharecropper / tenant (_bataidar_)**: needs costs and produce split with the landowner; often borrows from the landowner.
- **Woman farmer**: over 42% of the agricultural workforce but far less likely to own a phone. Voice-first plus shared-phone support is what makes her use possible.

### Counterparties (not users, but appear in data)

Labourers, input dealers, commission agents/traders, landowners/tenants. Their names, phone numbers and amounts are **third-party personal data** (see §9).

---

## 6. Scope by phase

| Phase                         | Timing            | Scope                                                                                                                                                                                                              | Success gate                                                                                     |
| ----------------------------- | ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| **P0 — Prototype / Demo Day** | by **6 Dec 2026** | Hindi Android app; voice orb + agent feed; Hisaab (core entries, balances, season summary); Mandi (MP, 3 crops); Crop doctor (photo + voice; live video is a stretch goal); morning briefing; 1 home-screen widget | Demo script runs live end-to-end: briefing → price question → payment recorded → photo diagnosed |
| **P1 — District pilot**       | ~Q1–Q2 2027 (TBD) | Production-grade hisaab, offline-first; live video crop call; follow-ups; full widget set; WhatsApp statement sharing; analytics; consent and privacy flows; cost instrumentation                                  | One MP district, real farmers; measure WAWF, retention, cost per farmer                          |
| **P2 — Scale**                | after pilot       | More languages and states; more crops; new agents (equipment hire, schemes, weather and irrigation, buyers and credit); WhatsApp channel; possibly iOS                                                             | Cost per farmer and retention targets met at multi-district scale                                |

Requirement priorities below: **P0** = needed for the prototype, **P1** = needed for the pilot, **P2** = later.

---

## 7. Functional requirements

### 7.1 Voice & conversation core (the "orb")

| ID   | Requirement                                                                                                                                                                                                                        | Pri                           |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------- |
| V-1  | One large, always-visible mic (orb) on every main screen starts a conversation; the farmer can speak naturally in Hindi, including Hindi–English code-mixing and regional accents.                                                 | P0                            |
| V-2  | Real-time, full-duplex voice: the assistant replies by voice with low latency; the farmer can **interrupt** (barge-in) and the assistant stops talking immediately.                                                                | P0                            |
| V-3  | Every voice turn also produces a visual: a card, chart or ledger update shown on screen alongside the spoken reply.                                                                                                                | P0                            |
| V-4  | A live transcript or caption of what Sarathi heard and said is visible (for literate family members and for trust), and can be hidden.                                                                                             | P1                            |
| V-5  | When the request is ambiguous ("Ramu ko paise diye" — how much?), the agent asks **one** short clarifying question rather than guessing.                                                                                           | P0                            |
| V-6  | A single conversation can span multiple agents and the reply combines them: an explicit roll-up ("आज का हाल बताओ" → all three agents) is P0; two intents in one sentence ("Ramu ko 500 diye, aur soybean ka bhav kya hai?") is P1. | P0 / P1                       |
| V-7  | Sarathi remembers farmer context (crops, plots, mandis, workers, dealers, past conversations) and uses it without re-asking. The farmer can ask "what do you know about me?" and correct it.                                       | P0 (basic) / P1 (view & edit) |
| V-8  | Voice persona: one consistent, respectful voice (e.g. addresses the farmer as "Ramesh ji"); short replies by default (≤ 2 sentences unless asked for more).                                                                        | P0                            |
| V-9  | Graceful network degradation: if the live voice connection fails or the network is poor, tell the farmer, keep what was captured, and offer a fallback (retry; for hisaab, queue a voice note or offer a tap-based entry).         | P0 (basic) / P1 (full)        |
| V-10 | Noise robustness: works in a field with wind, a tractor or people nearby; push-to-talk available as an alternative to open-mic.                                                                                                    | P1                            |
| V-11 | Per-farmer language preference. P0: Hindi (default) and English, for the UI, Cards, Briefing and voice; English voice is best-effort. Adding a regional language (Marathi, Gujarati, Bundeli/Malwi dialect steering…) needs only content (strings, prompts, templates, voice, Crop KB names), with no code change. Dialect configuration is P2.                                                                                                    | P0 (hi + en) / P2 (regional)  |
| V-12 | Voice sessions longer than the model's session limits must continue seamlessly for the user (no visible drop). See Appendix A for Gemini Live limits.                                                                              | P1                            |

### 7.2 Hisaab agent — farm books by voice

The ledger is the retention engine. It must be **trustworthy before it is clever**.

**Core concepts the product must model**

- **Season** (Kharif / Rabi / Zaid + year), **Plot/field** (name, area, owned/leased/batai), **Crop** per plot per season.
- **Parties:** labourer, input dealer, trader/commission agent, landowner/tenant, machine owner, other.
- **Entry types:**
  - Labour: wage earned (daily / per-task / _theka_), advance (_peshgi_), payment, settlement.
  - Expenses: seed, fertiliser, pesticide, irrigation (diesel/electricity), machine hire, transport, lease rent, mandi charges, interest, other.
  - Credit: _udhaar_ taken (e.g. from a dealer) / given, and repayments.
  - Income: crop sale (quantity, rate, mandi/trader, deductions), government payments (PM-KISAN, Bhavantar etc.), by-products.
  - Batai split rules per plot (cost-share % and produce-share %).

| ID   | Requirement                                                                                                                                                                                                                                                                     | Pri                           |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------- |
| H-1  | Record an entry by voice in natural Hindi, e.g. "रामू को आज 500 दिए", "DAP की 2 बोरी ली, 2700 की, उधार", "10 क्विंटल सोयाबीन 4850 में बेचा". Extract party, amount, type, category, date, quantity/rate, plot/crop.                                                             | P0                            |
| H-2  | **Confirm before money:** every entry that creates or changes money shows a confirmation card (who, what, how much, when) and reads it back. It is saved only on an explicit "haan" or a tap.                                                                                   | P0                            |
| H-3  | **Undo:** every saved entry has a visible undo (voice "galat hai, hatao" or tap) for at least 10 s, and can later be edited or deleted. Deletions are soft (auditable history).                                                                                                 | P0                            |
| H-4  | Voice corrections: in the confirmation step ("nahi, 500 nahi 400") the card updates before saving — P0. Editing or removing an older saved entry by voice ("वो 500 गलत था, 400 करो") — P1.                                                                                      | P0 / P1                       |
| H-5  | Resolve parties by name, with disambiguation ("Ramu Patel ya Ramu Yadav?") and quick creation of new parties. Handle nicknames and repeated names.                                                                                                                              | P0                            |
| H-6  | Balances per party (who owes whom, how much), computed deterministically: advances netted against wages, udhaar against repayments.                                                                                                                                             | P0                            |
| H-7  | Season summary: total sales, total costs, profit; "where money went" by category; per-crop and per-plot P&L.                                                                                                                                                                    | P0 (season) / P1 (per plot)   |
| H-8  | Labour view: per-worker days worked, wages earned, advances, paid, balance due; settle-up flow ("Ramu ka hisaab karo").                                                                                                                                                         | P0 (basic) / P1 (settle flow) |
| H-9  | Query the books by voice: "Shyam ka kitna baaki hai?", "Is season mein khaad pe kitna kharcha hua?", "Pichle hafte kya kya diya?"                                                                                                                                               | P0                            |
| H-10 | Sale entries capture quantity, rate, gross, deductions seen on the sale slip (hammali, tulai, commission, other) and net received. Optionally flag deductions not allowed under MP mandi rules.                                                                                 | P1 (flagging P2)              |
| H-11 | Batai / lease: split eligible costs and produce between farmer and landowner/tenant per plot rules; show each side's share.                                                                                                                                                     | P1                            |
| H-12 | Family labour can be logged (days) and optionally valued, so the "true" season profit can be shown alongside cash profit.                                                                                                                                                       | P2                            |
| H-13 | Share a party statement (PDF or image, Hindi) via WhatsApp, e.g. to a labourer or dealer.                                                                                                                                                                                       | P1                            |
| H-14 | Due reminders: Sarathi proactively reminds about settlement ("Ramu ka 2,400 baaki hai, 15 din ho gaye").                                                                                                                                                                        | P1                            |
| H-15 | Photo of a receipt or sale slip can be attached to an entry; later, extract an entry from the photo (with confirmation).                                                                                                                                                        | P1 (attach) / P2 (extract)    |
| H-16 | **Offline-first:** all hisaab reads and confirmed writes work offline and sync later without data loss or duplicates. Voice capture of new entries offline is queued and processed when back online (with confirmation then).                                                   | P1 (P0: reads offline)        |
| H-17 | Full export of the farmer's books (PDF/CSV) and data portability.                                                                                                                                                                                                               | P2                            |
| H-18 | Totals, balances and summaries are **never** produced by the language model; the agent only calls ledger operations, and all numbers shown or spoken come from computed results.                                                                                                | P0                            |
| H-19 | **Worker terms:** add a worker by voice with their arrangement — yearly (_saal-dar_, agreed amount for the year, e.g. "रामू को साल भर के लिए 60,000 में रखा"), daily rate, or per-unit rate (per kg picked, per acre cut) — plus start date. Balance logic depends on the type. | P0                            |
| H-20 | **Attendance and piece work:** record who came, who was on leave or half-day ("आज श्याम और गीता आए, रामू छुट्टी पर"), and per-unit output ("गीता ने 40 किलो तोड़ा"); earnings accrue automatically from the worker's terms.                                                     | P0                            |
| H-21 | **Sale price check:** every recorded sale is compared with that day's modal price at that mandi (from the Mandi agent) and shown as ₹ above/below.                                                                                                                              | P0                            |
| H-22 | Totals for any month as well as the season ("इस महीने कितना खर्च हुआ?"); monthly spend by category view.                                                                                                                                                                        | P0 (voice) / P1 (view)        |
| H-23 | Yearly-term reminders: warn when a yearly worker's term is ending or a large due is near.                                                                                                                                                                                       | P1                            |

### 7.3 Crop doctor — photo, voice and live video

| ID   | Requirement                                                                                                                                                                                                                                                                                                                                                                                       | Pri                                  |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------ |
| C-1  | Photo + spoken question ("पत्ते पीले क्यों हो रहे हैं?") returns: likely problem(s) (Hindi name and common name), the symptoms it matched, why, what to do now (treatment, generic product name, dose per acre/litre, timing, precautions, **and an organic/non-chemical option**), and what to watch for. P0 scope: common **soybean and wheat** diseases, pests and deficiencies (chana in P1). | P0                                   |
| C-2  | **Live video call** with Sarathi: the farmer points the camera at the crop and talks; the assistant can ask them to move closer, show the underside of a leaf, show the whole plant, etc.                                                                                                                                                                                                         | P1 (P0 stretch only; decided 27 Nov) |
| C-3  | Show uncertainty honestly: give up to the top 3 likely causes with confidence in plain words ("shayad", "pakka nahi"). Ask clarifying questions (crop stage, days since sowing/spraying, weather) before concluding.                                                                                                                                                                              | P0                                   |
| C-4  | Remedies must be **safe and lawful**: recommend only products registered with CIB&RC for that crop–pest combination, at label dosage, with safety precautions (PPE, pre-harvest interval). Prefer non-chemical / IPM options where valid. Never recommend banned products.                                                                                                                        | P0 (curated list for 3 crops)        |
| C-5  | Escalation: when confidence is low or the problem is severe or spreading, recommend contacting the local KVK or the Kisan Call Centre (1800-180-1551), with one-tap call.                                                                                                                                                                                                                         | P0                                   |
| C-6  | Field health history: each diagnosis is saved against the plot and crop with photos, date and outcome; viewable as a timeline.                                                                                                                                                                                                                                                                    | P1                                   |
| C-7  | Follow-ups: the agent schedules a check-back ("3 din baad plot 2 ki photo bhejna") and asks whether the remedy worked; outcomes are recorded.                                                                                                                                                                                                                                                     | P1                                   |
| C-8  | Knowledge grounding: answers are grounded in authoritative sources (ICAR, KVK, state agriculture department advisories) and, where useful, fresh web search; sources are kept with each diagnosis and shown on request.                                                                                                                                                                           | P0 (basic) / P1                      |
| C-12 | General crop questions without a photo ("सोयाबीन में खाद कब डालें?"), answered from the same grounded guidance.                                                                                                                                                                                                                                                                                   | P1                                   |
| C-13 | Spray timing: "आज स्प्रे करूँ?" warns against spraying if rain is forecast in the next 24–48 h.                                                                                                                                                                                                                                                                                                   | P1                                   |
| C-9  | Disclaimer and consent: a short, spoken-plus-shown statement that advice is guidance, not a guarantee; shown at first use and when the advice is chemical.                                                                                                                                                                                                                                        | P0                                   |
| C-10 | Spend on inputs suggested by crop doctor can flow into hisaab ("Haan, ye dawai le li, 450 ki") with a confirmation card.                                                                                                                                                                                                                                                                          | P1                                   |
| C-11 | Works with poor bandwidth: photos compressed client-side; video call degrades to photo mode on weak network.                                                                                                                                                                                                                                                                                      | P1                                   |

### 7.4 Mandi agent — prices, trends, where and when to sell

| ID   | Requirement                                                                                                                                                                                                                                    | Pri                                  |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------ |
| M-1  | Daily modal, min and max price for the farmer's crops across their nearby mandis (chosen at onboarding by location, or by name).                                                                                                               | P0                                   |
| M-2  | Price trend: 7 / 30 / 90-day direction, % change, highest and lowest (marked on a 30/90-day chart), with a one-line spoken insight ("सोयाबीन 2 हफ़्ते में 6% ऊपर, आज इंदौर देवास से ₹120 ज़्यादा"). Computed in code; the model only explains. | P0                                   |
| M-3  | Comparison across nearby mandis, ranked, ideally net of approximate transport cost.                                                                                                                                                            | P0 (ranking) / P2 (net of transport) |
| M-4  | Compare against MSP and relevant state schemes (e.g. Bhavantar) where applicable.                                                                                                                                                              | P1                                   |
| M-5  | Price alerts: "Soybean 5000 paar kare toh batana".                                                                                                                                                                                             | P1                                   |
| M-6  | Data freshness and source shown ("aaj subah ka bhav, Agmarknet"); stale or missing data is said plainly, never silently filled.                                                                                                                | P0                                   |
| M-7  | Price data is fetched once per mandi per day and shared across all farmers (cost and rate-limit requirement).                                                                                                                                  | P0                                   |
| M-8  | Price history is built and stored by us over time, independent of a single upstream source's availability. **Backfill the last 90 days at setup** so trends work from day one.                                                                 | P0                                   |
| M-10 | Price on a past date: "पिछले हफ़्ते देवास में क्या था?"                                                                                                                                                                                        | P1                                   |
| M-9  | No "sell now" financial guarantees; insight is framed as information ("bhav badh raha hai"), not advice to hold or sell.                                                                                                                       | P0                                   |

### 7.5 Proactive agents — morning briefing, follow-ups, alerts

| ID  | Requirement                                                                                                                                                                                                                 | Pri                                                 |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------- |
| P-1 | Morning briefing (default 6:00 AM, farmer-configurable): one short spoken update combining prices, dues and pending follow-ups, e.g. "Soybean ₹4,850, Indore sabse upar. Ramu ka ₹2,400 baaki. Plot 2 ki photo bhejni hai." | P0                                                  |
| P-2 | Briefing delivered as a notification that plays with one tap, and is also available as a card in the agent feed and on a widget. Audio is pre-generated so playback works on weak networks.                                 | P0 (in-app) / P1 (notification audio)               |
| P-3 | Agent feed on Home: a chronological list of what agents did and what needs attention ("3 agents worked for you today"). Each card is actionable by voice or tap.                                                            | P0                                                  |
| P-4 | Follow-ups from any agent (crop check-back, due settlement, price alert) with one-tap or voice response.                                                                                                                    | P1                                                  |
| P-5 | Notification discipline: no more than N proactive notifications per day (default to be set); quiet hours; per-agent opt-out.                                                                                                | P1                                                  |
| P-6 | Weather warning relevant to field work (rain before spraying or harvest) in the briefing and as an alert.                                                                                                                   | P1 (P0 stretch if the weather API is wired in time) |

### 7.6 Reports & visual insights ("live reports")

"Live" means every view updates the moment an entry is confirmed or a price arrives; no manual refresh.

| ID  | Requirement                                                                                                                                                                                                                 | Pri |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- |
| R-1 | Home: greeting, agent feed, today's key numbers (crop price, total dues), orb.                                                                                                                                              | P0  |
| R-2 | Farm books dashboard: season sales, costs, profit; "where money went" bar; labour balances; dues to and from dealers.                                                                                                       | P0  |
| R-3 | Price analysis: price, change, trend chart, nearby mandi comparison, one-line insight.                                                                                                                                      | P0  |
| R-4 | Crop health: per-plot health timeline with photos and outcomes.                                                                                                                                                             | P1  |
| R-5 | Every chart is readable without reading much: large numbers, ₹ formatting in Indian style (₹1,85,000), colour plus icon cues, a Hindi label, and a **"sunao" (read it to me) button** that speaks the chart's key takeaway. | P0  |
| R-6 | Season-over-season comparison ("is saal vs pichle saal").                                                                                                                                                                   | P2  |
| R-7 | Any report can be asked for by voice ("Is season ka hisaab dikhao") and opens directly.                                                                                                                                     | P0  |

### 7.7 Home-screen widgets (Android)

| ID  | Requirement                                                                                                                                                                     | Pri   |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----- |
| W-1 | **"Bolo" mic widget:** one tap opens Sarathi directly into listening mode. (A widget cannot record audio itself; it must launch the app straight into the voice session.)       | P0    |
| W-2 | **Mandi price widget:** today's price for the farmer's main crop and best nearby mandi, with an up/down indicator.                                                              | P0/P1 |
| W-3 | **Hisaab widget:** total dues (to pay / to receive) and season profit-so-far. Privacy toggle to hide amounts on a shared phone.                                                 | P1    |
| W-4 | **Briefing widget:** today's briefing headline with a play button.                                                                                                              | P1    |
| W-5 | Widgets refresh when the underlying data changes (after an entry or a price fetch), not only on a timer; they show the "as of" time and work offline from the last cached data. | P1    |
| W-6 | Widgets render correctly on low-end devices and common launchers, in light and dark mode, at Hindi text sizes.                                                                  | P1    |

### 7.8 Onboarding, identity & account

| ID  | Requirement                                                                                                                                                                                                                                      | Pri                  |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------- |
| O-1 | Phone-number OTP login with auto-read OTP; no email, no password. Needed at P0 because Demo Day runs on our phones and judges' phones, each with its own account. New accounts can start from a **sample farm** (an isolated copy of the demo data) or set up their own farm by voice. *(Changed 29 Nov: was P1.)*                                                                                                                        | P0                   |
| O-2 | **Voice onboarding** in under 3 minutes: name, village/district, crops with area, plots, nearby mandis, regular workers and dealer. Everything can be skipped and filled later by conversation ("2 बीघा चना और लगाया" updates the profile — P1). | P0                   |
| O-8 | **Local land units:** accept area in _bigha_ as well as acres/hectares; the bigha-to-acre factor varies by region, so ask or set it per district and store a canonical unit.                                                                     | P0                   |
| O-3 | Permissions (mic, camera, notifications, location) are requested in context with a spoken one-line reason.                                                                                                                                       | P0                   |
| O-4 | Consent: clear spoken-plus-shown consent for data collection and processing, in Hindi, with the ability to withdraw. Must meet DPDP Rules obligations before the pilot starts in earnest (see §9).                                               | P1 (P0 basic)        |
| O-5 | Shared phone: optional app lock (PIN or biometric) and "hide amounts" mode. Multiple farmer profiles on one phone are deferred, but data models must not assume one farmer per device forever.                                                   | P1 / P2              |
| O-6 | Account recovery on a new phone via the same number, with full data restored from the cloud.                                                                                                                                                     | P1                   |
| O-7 | Delete my account and data, by voice or settings, with confirmation.                                                                                                                                                                             | P1                   |

### 7.9 Platform & extensibility

| ID  | Requirement                                                                                                                                                                                                                                           | Pri |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- |
| X-1 | New agents (equipment hire, schemes such as PM-KISAN, PMFBY and KCC, weather and irrigation, buyers and credit) can be added without changing the orb, feed, confirmation and report patterns. An agent declares its tools, cards and proactive jobs. | P1  |
| X-2 | All agent actions go through defined, validated tools with server-side checks (e.g. a payment amount must be positive and the party must exist). The model never writes directly to data.                                                             | P0  |
| X-3 | Additional channels (WhatsApp, IVR) can reuse the same agents later.                                                                                                                                                                                  | P2  |
| X-4 | Admin/ops console: view anonymised usage, failed intents, cost per farmer; manage curated crop-remedy content; manage mandi list.                                                                                                                     | P1  |

---

## 8. Key user journeys (acceptance scenarios)

These double as the **Demo Day script** (P0) and as end-to-end test cases.

1. **Morning briefing.** 6:00 AM notification → farmer taps → hears "Suprabhat Ramesh ji. Soybean aaj ₹4,850, Indore sabse upar, ₹120 badha. Ramu ka ₹2,400 baaki hai. Plot 2 ki photo bhejni hai." → Home shows the same three cards.
2. **Price question.** "Aaj soybean ka bhav kya hai?" → spoken answer within ~1.5 s, plus a price-analysis screen with a 30-day trend and 3 nearby mandis ranked.
3. **Payment by voice.** "Ramu ko aaj 500 diye" → the agent asks "Peshgi ya majdoori?" → "Peshgi" → confirmation card "Ramu · Peshgi · ₹500 · Aaj" plus read-back → "Haan" → saved; Ramu's balance and season costs update instantly; undo visible for 10 s.
4. **Correction.** "Nahi, 400 tha" right after → the card updates to ₹400 → "Haan" → saved once (no duplicate).
5. **Crop diagnosis.** Farmer opens a video call (or takes a photo), "Patte peele kyon ho rahe hain?" → the agent asks crop stage and recent spraying → gives 1–3 likely causes with confidence, a safe remedy at label dose, and when to escalate → saves to plot history → schedules a 3-day follow-up.
6. **Books query.** "Is season mein kitna fayda hua?" → "Abhi tak ₹73,000 ka fayda. Sabse zyada kharcha majdoori pe." → farm books dashboard opens.
7. **Offline.** No network in the field → farmer opens Hisaab and sees balances (cached) → tries a voice entry → told it will be done when the network returns → syncs later and asks for confirmation.

---

## 9. Non-functional requirements & constraints

### Performance & devices

- **NF-1** Target devices: Android 10+ with **3 GB RAM** as the minimum supported. The submission said 2–3 GB; see Q-DEV. Smooth (≥ 50 fps) core screens on such a device.
- **NF-2** App install size ≤ 30 MB (target); cold start to a usable orb ≤ 3 s on the minimum device.
- **NF-3** Voice latency: median ≤ 1.5 s, p90 ≤ 3 s from end of speech to start of spoken reply on 4G. A visual "thinking" cue appears within 300 ms.
- **NF-4** Mobile data: report and minimise MB per voice-minute and per video-minute; photo upload ≤ 300 KB by default.
- **NF-5** Battery: a 5-minute voice session must not noticeably drain or heat a low-end phone; no always-on background mic.

### Reliability & data integrity

- **NF-6** Zero lost or duplicated confirmed ledger entries across offline/online transitions, retries and app kills (idempotent writes).
- **NF-7** Every money entry is auditable: who, when, by voice or tap, original utterance text (not audio), edits and undo history.
- **NF-8** Graceful failure: any AI or upstream failure produces a clear spoken message and a fallback; never a silent failure or a hallucinated number.

### Privacy, security & compliance

- **NF-9** **Raw voice audio is not stored** by default (stated in the submission). Transcripts of hisaab utterances may be kept for audit and quality with consent; define retention.
- **NF-10** **DPDP Act 2023 + DPDP Rules 2025:** notice, consent, security, breach and children's obligations apply from about **13–14 May 2027**. The pilot must be compliant by then and ideally from day one. This covers:
  - consent and withdrawal
  - breach notification (to users and the Board; detailed report within 72 h)
  - processing logs kept for ≥ 1 year
  - erasure on request and for inactive accounts
  - verifiable parental consent for any user under 18
- **NF-11** Third-party data: labourer, dealer and trader names and phone numbers are personal data of people who never consented to Sarathi. Minimise what is stored, never contact them without the farmer's action (e.g. the farmer shares a statement), and decide the lawful basis (Q-LEGAL).
- **NF-12** Model-provider data terms: use only paid/enterprise tiers where data is **not used for training**. Note that Gemini Live processing is currently in **US/EU regions, not India** (Appendix A). **Decision:** acceptable for the pilot with clear disclosure in the privacy notice; revisit before May 2027 (Q-RESIDENCY).
- **NF-13** Secrets are never shipped in the app; client connections to AI services use short-lived, scoped credentials.
- **NF-14** Agronomic safety: the curated remedy list for the target crops must be reviewed by a qualified agronomist (KVK/ICAR or hired) before the pilot.

### Portability (model- and OS-agnostic)

- **NF-15** The voice/AI provider sits behind a product-level interface (start session, stream audio and video, receive audio, tool calls, interruption, session resume). Swapping Gemini Live for another real-time model, or for a cascaded STT → LLM → TTS pipeline (e.g. Sarvam, Bhashini, AI4Bharat), must not require changes to agent tools, ledger logic, UI or reports.
- **NF-16** Agent definitions (tools, prompts, guardrails) are model-agnostic and tested with an evaluation set (Hindi utterances → expected tool calls) that can be re-run against any candidate model.
- **NF-17** Flutter is the only app codebase. OS-specific code (widgets, background tasks, audio session handling, notifications) is isolated behind platform interfaces so iOS can be added later.
- **NF-18** All farmer data is stored in our own schema and is exportable; no business data lives only inside a model provider's memory or session.

### Quality, evaluation & observability

- **NF-19** Hindi voice evaluation set: ≥ 300 real or realistic farmer utterances (accents, noise, code-mixing, MP dialects) covering hisaab, mandi and crop intents. Track intent accuracy, slot accuracy (amount, party) and task success on every model or prompt change.
- **NF-20** Crop-doctor evaluation set of labelled images for the target crops' common diseases and pests; report top-1 and top-3 accuracy. Independent studies show real-world accuracy is far below vendor claims (Appendix B).
- **NF-21** Instrumentation for every metric in §3, cost per session, and per-tool failure rates, without logging raw audio.

### Accessibility & localisation

- **NF-22** All UI strings in Hindi (Devanagari), large type (≥ 16 sp body), high contrast, icons alongside text, ₹ in Indian digit grouping, dates in Hindi format; numerals style decided in Q-NUM.
- **NF-23** Every screen is fully usable by voice alone, and every critical action is also possible by touch.
- **NF-24** Internationalisation from day one. No user-facing text is hard-coded:
  - UI strings, spoken templates, prompts and content names are keyed by locale;
  - numbers, dates and number words are formatted per locale;
  - stored data carries structured values, not rendered sentences.

  P0 locales are `hi` (default) and `en`. A new locale must be a content-only change.

---

## 10. Dependencies & external data

| Dependency                                                   | Use                                              | Notes / risk                                                                                             |
| ------------------------------------------------------------ | ------------------------------------------------ | -------------------------------------------------------------------------------------------------------- |
| Gemini Live API (real-time voice + video)                    | Orb, live crop call                              | Session limits, regions, SDK coverage; see Appendix A                                                    |
| Gemini multimodal + function calling                         | Agents, photo diagnosis                          | Swappable per NF-15                                                                                      |
| Google Search grounding                                      | Fresh answers for crop and weather questions     | Costed per request beyond the free quota                                                                 |
| Agmarknet / data.gov.in                                      | Daily mandi prices                               | Known quality issues: inconsistent reporting, delays, gaps. API availability needs verification (Q-DATA) |
| MP Mandi Board / eNAM                                        | Possibly better MP coverage                      | No public API found; explore partnership                                                                 |
| IMD / Meghdoot / weather API                                 | Spray and harvest weather                        | P2                                                                                                       |
| ICAR / KVK / CIB&RC                                          | Crop advisory and registered-pesticide reference | Needs curation and expert review                                                                         |
| Phone OTP auth, push notifications, cloud storage, scheduler | Platform                                         | Commodity                                                                                                |

---

## 11. Competitive landscape & positioning

| Player                                                                                  | What they do                                       | Our difference                                                                                                                                                                   |
| --------------------------------------------------------------------------------------- | -------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Bharat-VISTAAR** (Govt of India, Feb 2026; voice line 155261, AI assistant "Bharati") | Advisory using AgriStack, ICAR, IMD and mandi data | Closest threat for Q&A. Sarathi's moat is **the farmer's own books and memory plus actions**, not general advice. Explore integrating with it rather than competing on advisory. |
| Plantix                                                                                 | Photo crop diagnosis, very large user base         | Single-purpose, not voice-first, no books; independent accuracy is far below claims                                                                                              |
| Farmer.Chat, KissanAI                                                                   | Voice/AI advisory chatbots                         | Q&A only; no ledger, no proactive agents                                                                                                                                         |
| DeHaat, AgroStar, BharatAgri, IFFCO Kisan                                               | Input commerce plus advisory                       | Advice tied to selling inputs; we stay neutral                                                                                                                                   |
| Khatabook, OkCredit                                                                     | Ledger apps for shopkeepers                        | Not farm-aware (seasons, batai, peshgi, mandi slips); text-first                                                                                                                 |
| Kisan Call Centre                                                                       | Human expert hotline                               | We escalate to it, not replace it                                                                                                                                                |

**Positioning:** _"The only assistant that knows your farm's money, your crops and your mandi, and that you just talk to."_

---

## 12. Risks

| Risk                                                               | Impact                     | Mitigation                                                                                            |
| ------------------------------------------------------------------ | -------------------------- | ----------------------------------------------------------------------------------------------------- |
| Hindi/dialect speech errors in names and numbers corrupt the books | Trust collapse             | Confirm card plus read-back; numbers confirmed in words _and_ digits; eval set; correction by voice   |
| Wrong crop advice causes crop loss or harm                         | Farmer harm, liability     | Curated registered remedies; top-3 with uncertainty; escalation; disclaimers; expert review           |
| AI cost per farmer too high (real-time audio is the main driver)   | Unsustainable              | Short turns; shared price cache; pre-generated briefings; cost dashboards; cascaded-pipeline fallback |
| Data residency or DPDP non-compliance                              | Legal, trust               | Privacy notice, consent, region decision before pilot; compliance by May 2027                         |
| Mandi data stale or wrong                                          | Bad sell decisions         | Show source and time; never interpolate silently; build our own history; multiple sources             |
| Live video fragile on weak networks                                | Demo or pilot failure      | Photo fallback; degrade gracefully; P0 live video only if stable                                      |
| Proactive agents feel spammy                                       | Notifications muted, churn | Daily cap; relevance rules; per-agent opt-out                                                         |
| Shared-phone privacy (family sees balances)                        | Discomfort, abandonment    | Hide-amounts mode, app lock                                                                           |
| Government tool (Bharat-VISTAAR) commoditises advisory             | Weaker differentiation     | Lead with books and memory; integrate rather than compete                                             |
| 9-day runway to Demo Day                                           | Scope blowout              | Strict P0 list; demo-path hardening over breadth                                                      |

---

## 13. Open questions

Grouped by who probably owns the answer. IDs are referenced above.

**Product & scope**

1. ~~**Q-WEDGE**~~ **Decided (27 Nov):** equal weight across hisaab, mandi and crop doctor. The morning briefing and agent feed tie them together; onboarding introduces all three. Revisit with pilot data.
2. ~~**Q-VIDEO**~~ **Decided (27 Nov):** photo plus voice for Demo Day; the live video call is a stretch goal and a P1 requirement.
3. **Q-WIDGET:** Which widget(s) for P0? Recommendation: the "Bolo" mic widget and the mandi price widget.
4. **Q-BATAI:** How common are batai and lease arrangements among target farmers? Should they move to P0?
5. **Q-USERS:** Are there multiple household members per account (a son records entries for the father)? Is that a single shared login or separate users?
6. **Q-PILOT:** Which district, how many farmers, what timeline, and through which partner (FPO, NGO, KVK, dealer network)?

**Technical constraints that change scope** 7. **Q-MODEL (partly settled, 28 Nov):** the team has chosen Gemini Live on Vertex AI (us-central1) with an ADK coordinator, following the 26 Nov hackathon session. Still open: which Live model, and whether `gemini-3.8-live` is actually accessible on Vertex (some users report allowlist errors). Which Live model for P0? Firebase's Flutter SDK currently reaches only the older/preview Live models. The newest model (`gemini-3.8-live`) needs our own client plus ephemeral tokens (Appendix A). Do we accept the simpler path for the demo? 8. ~~**Q-RESIDENCY**~~ **Decided (27 Nov):** US/EU processing is acceptable for the pilot, disclosed in the privacy notice. Revisit before DPDP obligations apply (~May 2027). 9. **Q-DEV:** What is the minimum device spec: 2 GB RAM (submission) or 3 GB (recommended)? 10. **Q-OFFLINE:** How much must work offline at P0? Reads only, or queued voice entries?

**Data & partners** 11. **Q-DATA:** Confirm that the data.gov.in mandi API is live and its rate limits; explore MP Mandi Board or eNAM access. 12. **Q-AGRO:** Who reviews crop advice (KVK partner, hired agronomist)? What is the curated disease and pest list for the 3 crops?

**Business** 13. **Q-ECON:** Target cost per active farmer per month, and the business model (free, freemium, B2B2C via FPOs or input companies, government)? At published Live API rates, a minute of two-way audio costs roughly ₹1–2. 14. **Q-LEGAL:** What is the lawful basis for storing counterparties' data, and who drafts the privacy notice and consent text in Hindi? 15. **Q-NUM:** Should the UI show Devanagari numerals (४,८५०) or Western digits (4,850)? Recommendation: Western digits, which farmers see on mandi boards and receipts. Validate with users.

---

## 14. Glossary

| Term                 | Meaning                                                         |
| -------------------- | --------------------------------------------------------------- |
| Hisaab               | Accounts / books                                                |
| Peshgi               | Advance paid to a labourer against future wages                 |
| Majdoori             | Wages (often daily)                                             |
| Theka                | Contract, either per-task labour or a cash land lease           |
| Batai / Adhiya       | Sharecropping, with costs and produce split (often 50:50)       |
| Udhaar               | Credit, e.g. inputs bought from a dealer and paid after harvest |
| Arhtiya / Adtiya     | Commission agent at the mandi                                   |
| Hammali / Tulai      | Loading / weighing charges at the mandi                         |
| Mandi                | Regulated agricultural market (APMC)                            |
| MSP                  | Minimum Support Price                                           |
| Kharif / Rabi / Zaid | Monsoon / winter / summer cropping seasons                      |
| KVK                  | Krishi Vigyan Kendra, the district agricultural science centre  |
| KCC                  | Kisan Call Centre (1800-180-1551); also Kisan Credit Card       |
| CIB&RC               | Central Insecticides Board & Registration Committee             |
| DPDP                 | Digital Personal Data Protection Act 2023 / Rules 2025          |

---

## Appendix A — Gemini Live: facts that constrain the product (as of Nov 2026)

Verify each item before implementation; the documentation has inconsistencies.

- **Models:**
  - `gemini-3.8-live` (stable, Sep 2026)
  - `gemini-3.8-live-extended-thinking`
  - `gemini-3.1-flash-live-preview`
  - `gemini-2.5-flash-native-audio` (preview/GA variants)
- **Languages:** Hindi and major Indian languages are supported. You cannot set a language code; the model auto-detects and code-switches, so steer it via the system instruction. Published language counts are inconsistent (70 / 97+ / 99).
- **Audio:** 16 kHz PCM in, 24 kHz out. VAD is configurable and on by default. Barge-in is supported: the server cancels generation and the client must flush playback.
- **Video:** at most 1 frame per second.
- **Session limits without context compression:** **15 min audio-only, 2 min audio+video**. Connections last about 10 min with a `GoAway` warning. Session resumption handles are valid for 2 h. Context compression allows unlimited sessions. This drives V-12 and the design of the live crop call.
- **Tools:**
  - Function calling: 3.8 Live supports sync and async (non-blocking); 3.1 Flash Live is sync only.
  - Google Search grounding is supported.
- **Client access:**
  - Ephemeral tokens let the app connect directly without shipping keys.
  - Firebase AI Logic (Flutter) supports Live, but **not** `gemini-3.8-live` (preview, no SLA).
- **Regions:** Vertex 3.8 Live ML processing runs in **US/EU only; no asia-south1**.
- **Data terms:** the paid tier is not used for training; the free tier may be.
- **Pricing (paid, USD):**
  - Audio in ≈ $0.005/min, audio out ≈ $0.018/min, video in ≈ $0.002/min.
  - Search grounding is $14 per 1,000 requests after 5,000 free per month.
- **Alternatives for NF-15:**
  - OpenAI Realtime (more expensive)
  - Sarvam AI (Indian STT at ₹0.49/min, TTS, LLM)
  - Bhashini (free government Indic speech stack)
  - AI4Bharat open models
  - No public benchmark compares native speech-to-speech with a cascaded pipeline for Hindi, so **test on our own farmer audio**.

## Appendix B — Research summary

### Executive summary

The opportunity holds up. MP farmers are mostly smartphone-capable but low-literacy, voice is their preferred input, and no product combines farm books with advisory and prices in voice. The main external risks are:

- the government's free voice advisory (Bharat-VISTAAR)
- crop-diagnosis accuracy and liability
- DPDP compliance by May 2027
- Gemini Live's region and session constraints
- per-minute voice cost

### Key themes

1. **Users and access.**
   - 79% of rural male and 76% of rural female mobile owners have smartphones, but 51.6% of rural women own no phone. Phones are often shared. _[NSO CMS Telecom 2025]_
   - MP female illiteracy is 38.6%. _[PLFS 2023-24 via Free Press Journal]_
   - The average MP landholding is 1.57 ha. _[Agri Census via Springer]_
   - Data costs about ₹9/GB. _[DoT]_
   - Device spec distribution: no authoritative data; 3–4 GB RAM is assumed _[Inference]_.
2. **Data quality.**
   - Agmarknet covers about 3,200 markets but has known reporting delays, gaps and errors. _[NMDS, agriculture.institute]_
   - MP has 139 eNAM mandis. _[Lok Sabha AU1504]_
   - Third-party price sites are often stale _[agent observation]_.
3. **Competition.**
   - Bharat-VISTAAR was launched in Feb 2026 with Hindi voice. _[Free Press Journal]_
   - Plantix's field accuracy was 51% top-1 and 80% top-3 after tuning, against vendor claims above 90%. _[GSMA/CABI]_
   - Farmer.Chat found voice is the preferred input. _[Digital Green]_
   - Trust builds slowly and depends on the source. _[CGIAR, Stanford Avaaj Otalo]_
4. **Domain.**
   - Batai is mostly oral and 50:50 in MP. _[PARI]_
   - MP law makes the commission agent recover commission from the trader, not the farmer; hammali and tulai are levied by the market committee. _[MP Krishi Upaj Mandi Adhiniyam s.37(4), s.17(2)(b)]_
   - Wheat MSP is ₹2,585 for RMS 2026-27 against an A2+FL cost of ₹1,239/qtl. _[PIB]_
   - Soybean traded 39% below MSP in Oct 2025. _[Business Standard]_
5. **Regulation.**
   - DPDP Rules were notified in Nov 2025; core duties apply about 18 months later (May 2027). Breach reports are due within 72 h; logs must be kept for ≥ 1 year; under-18s need parental consent. _[PIB; AZB; DSCI]_
   - A payment aggregator needs RBI authorisation with ₹15 cr net worth, which is why money movement is a non-goal. _[RBI Master Directions]_
   - The Insecticides Act treats unregistered-use recommendations as misbranding risk. _[Insecticides Act 1968 s.3(k)]_

### Key takeaways

1. Lead with **hisaab plus memory** as the moat; advisory alone competes with a free government service _[Inference]_.
2. Make **confirmation, read-back and undo** non-negotiable in hisaab; speech errors on names and numbers are the top trust risk _[Inference]_.
3. Treat crop doctor as **triage with uncertainty plus escalation**, with expert-curated remedies limited to registered products.
4. Design the live session for **2-minute video and 15-minute audio** limits (resumption and compression) from the start.
5. Decide **data residency** and **cost per farmer** before the pilot; both may push toward a cascaded Indic speech stack, which NF-15 keeps possible.
6. Build our **own price history** and show freshness; do not trust a single upstream feed.

### Sources

- **Gemini and AI providers:**
  - aistudio.google.com/docs/live-api (capabilities, session-management, tools, ephemeral-tokens, best-practices, pricing, terms)
  - firebase.google.com/docs/ai-logic/live-api
  - docs.cloud.google.com (Gemini 3.8 Live, locations)
  - developers.openai.com/api/docs/pricing
  - docs.sarvam.ai
  - PIB (Bhashini, Feb 2026)
- **Market:**
  - NSO CMS Telecom 2025 (via PARI / Business Standard)
  - Free Press Journal (MP literacy, connectivity, Bharat-VISTAAR)
  - desagri.gov.in NMDS
  - Lok Sabha AU1504 (eNAM)
  - FAO / GSMA (Plantix)
  - arXiv 2409.08916 and 60 Decibels (Farmer.Chat)
  - CGIAR / IFPRI (voice advisory lessons)
  - PIB (PM-KISAN, KCC)
  - Swarajya (AgriStack)
- **Domain and regulation:**
  - PARI (batai)
  - IndianKanoon (MP Mandi Act, MP Bataidar Act, Insecticides Act)
  - PIB MSP 2026-27
  - Business Standard (soybean prices)
  - PIB DPDP Rules
  - AZB, Bar & Bench, DSCI (DPDP timelines)
  - RBI PA Master Directions
  - home_widget GitHub/pub.dev
  - Android developer docs (widget update limits)

### Methodology

- Read all 12 pages of the submission PDF.
- Ran three parallel web-research agents (Claude) on Gemini Live and alternatives, Indian farmer and market context, and farm bookkeeping plus regulation plus Flutter widgets.
- Gemini and Codex CLIs were not installed, so the multi-provider workflow could not run; all synthesis is Claude-only.
- **Gaps:**
  - MP-specific cost of cultivation (CACP)
  - MP mandi sale-slip format
  - CIB&RC crop–pest label list
  - data.gov.in API status (the page returned 403)
  - Vertex Live pricing
  - Hindi accuracy or latency benchmarks for any real-time model
  - retention benchmarks for Indian farm AI apps
