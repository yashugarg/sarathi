# Sarathi

Sarathi is a voice-first assistant that keeps a smallholder **Farmer**'s books, tracks mandi prices and triages crop problems, all through conversation in Hindi.

## People and farm

**Farmer**:
The person Sarathi works for; owns the books, plots and conversations.
_Avoid_: user, customer, account

**Party**:
Someone the **Farmer** has money dealings with: a **Worker**, **Dealer**, **Trader**, landowner or tenant. Parties never use Sarathi themselves.
_Avoid_: contact, counterparty, person

**Worker**:
A **Party** who does farm labour for the **Farmer** under **Terms**.
_Avoid_: labour, employee, mazdoor (in code)

**Terms**:
The pay arrangement agreed with a **Worker**: **Yearly**, **Daily** or **Per-unit**.
_Avoid_: contract, plan

**Yearly terms** (_saal-dar_):
A fixed amount agreed for the year, paid in parts.

**Daily terms**:
A rate per **Work day**.

**Per-unit terms**:
A rate per unit of output (per kg picked, per acre cut), earned through **Piece work**.

**Dealer**:
A **Party** who sells inputs to the **Farmer**, often on **Udhaar**.
_Avoid_: shop, vendor

**Trader**:
A **Party** or commission agent (_arhtiya_) who buys produce at a **Mandi**.
_Avoid_: buyer, agent

**Plot**:
A named piece of land the **Farmer** farms, owned, leased (_theka_) or shared (_batai_).
_Avoid_: field, khet (in code), land

**Season**:
One cropping period: Kharif, Rabi or Zaid of a given year. Books and profit are reckoned per Season.
_Avoid_: crop cycle, year

**Bigha**:
A local land unit whose size in acres varies by district; Sarathi always stores acres.

## Books (Hisaab)

**Entry**:
A confirmed record in the **Farmer**'s books, of one kind: **Payment**, **Advance**, **Work day**, **Piece work**, **Input purchase**, **Udhaar repayment** or **Sale**. Entries are never deleted, only **Voided**.
_Avoid_: transaction, record, log

**Draft**:
A proposed **Entry** that Sarathi has understood and shown, waiting for the **Farmer**'s **Confirmation**.
_Avoid_: pending entry, temp entry

**Confirmation**:
The **Farmer**'s explicit "haan" (spoken after seeing the **Draft**) or tap that turns a **Draft** into an **Entry**.
_Avoid_: approval, commit

**Void**:
Cancelling a saved **Entry** while keeping its history; what "undo" does.
_Avoid_: delete, remove

**Payment**:
Money the **Farmer** gives a **Worker** against wages already earned.

**Advance** (_peshgi_):
Money the **Farmer** gives a **Worker** before it is earned.

**Work day**:
A **Worker**'s attendance on a date: present, half day or leave.
_Avoid_: attendance record, shift

**Piece work**:
A quantity of output by a **Worker** on **Per-unit terms**.

**Input purchase**:
Buying seed, fertiliser, spray, diesel or equipment hire, paid in cash or on **Udhaar**.
_Avoid_: expense (for this kind specifically)

**Udhaar**:
Credit owed by the **Farmer**, typically to a **Dealer**, settled by **Udhaar repayment**.
_Avoid_: loan, debt, credit (in code)

**Sale**:
Produce the **Farmer** sold: crop, quantity, rate, **Mandi** or **Trader**, and deductions.
_Avoid_: income (for this kind specifically)

**Balance**:
What the **Farmer** owes a **Party** (positive) or is owed or has advanced (negative), derived from **Entries** and **Terms**.
_Avoid_: due, outstanding (as nouns in code)

**Season summary**:
Sales, costs by category and profit for a **Season**, derived from its **Entries**.
_Avoid_: report, P&L (in UI)

**Sale check**:
The comparison of a **Sale**'s rate with that day's **Modal price** at that **Mandi**.

## Prices (Mandi)

**Mandi**:
A regulated agricultural market where the **Farmer** may sell.
_Avoid_: market, APMC (in code)

**Modal price**:
The most common traded price for a crop at a **Mandi** on a date, in ₹ per quintal; the headline price.
_Avoid_: rate, average price

**Price series**:
The stored history of daily min, **Modal** and max prices for one crop at one **Mandi**.

**Stale price**:
The latest available price when a **Mandi** did not report for the requested date; always shown with its date.

## Crop health (Crop doctor)

**Diagnosis**:
Sarathi's assessment of a crop problem from a photo and the **Farmer**'s answers: up to three likely **Problems**, each with a confidence.
_Avoid_: prediction, detection

**Problem**:
A disease, pest or deficiency listed in the **Crop KB**.
_Avoid_: disease (as the general term), issue

**Remedy**:
The curated treatment for a **Problem**: product, dose, timing, precautions and an organic option.
_Avoid_: solution, prescription

**Crop KB**:
The expert-curated, sourced list of **Problems** and **Remedies** for the supported crops; the only place a **Remedy** can come from.
_Avoid_: knowledge base, database

**Escalation**:
Advising the **Farmer** to contact the Kisan Call Centre or the local KVK.

## Conversation and agents

**Sarathi**:
The single voice the **Farmer** talks to; it routes work to the **Agents**.
_Avoid_: bot, chatbot, assistant (in code)

**Agent**:
One of Sarathi's specialists (**Mandi agent**, **Hisaab agent**, **Crop doctor**), each owning its own **Tools**, **Cards** and scheduled work.

**Tool**:
A validated action an **Agent** offers to Sarathi; the only way the conversation reads or changes data.
_Avoid_: function, skill, command

**Card**:
A visual answer shown alongside a spoken reply, built only from **Tool** results.
_Avoid_: widget (reserved for home-screen widgets), tile, message

**Orb**:
The mic control (on Home and on the Bolo widget) that starts a **Session**. The Session itself runs on the Talk screen (`/orb`), which shows captions and **Cards**.

**Session**:
One continuous voice conversation between the **Farmer** and **Sarathi**.
_Avoid_: call, chat

**Roundup**:
The combined update from all **Agents**: price, top **Balances** due, crop follow-ups.

**Briefing**:
The morning **Roundup**, pre-recorded as audio and delivered as a notification.
_Avoid_: digest, summary

**Sample farm**:
A copy of the demo **Farmer**'s data placed in a new account, so someone can try Sarathi without setting up their own farm. Each account's copy is its own.
_Avoid_: demo account, test data

**Feed**:
The chronological record of what **Agents** did and what needs attention, stored as structured items. The app preloads it; no screen shows it today.
_Avoid_: timeline, activity log
