# The money confirmation gate is enforced in code, not by the prompt

Money Tools only create Drafts, and `hisaab_confirm` is accepted only when all of these hold:

- the Draft is complete;
- after its current Card version was shown, the Farmer's spoken turn was classified **in code** as an affirmation, with negation winning over affirmation;
- the spoken read-back of that version passed the number check;
- or, instead of the above, the Farmer tapped confirm on that version.

Gate state lives on the Draft in Firestore, so it survives dropped connections. Any amend resets consent. "No money without haan" (PRD H-2) is the product's core trust promise. A model that skips the confirmation, misreads a "nahi" or speaks a different number would break it silently, and a prompt instruction alone can't guarantee any of that. Mechanics are in HLD §9.2 and §9.4.

**Considered options:** prompt-only confirmation; "the farmer spoke after the card" without classifying what they said. A reviewer found that the second one lets "nahi" save the Entry.
