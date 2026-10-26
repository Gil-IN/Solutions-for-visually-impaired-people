# Bulk-generation prompts for Culture & Mind

No model produces 1,000 accurate items in one reply. The reliable route is
**20 batches of 50**, each checked by the validator, then a fact-checking pass.

```
for each game:
  run PROMPT A with BATCH_SIZE=50, a new ID_START and a new category focus   (×20)
  save each reply as raw/<game>_batch_NN.json
  python3 Tools/validate_packs.py raw/                # fix or delete flagged items
  run PROMPT B (fact-check) on each batch            # remove anything it flags
  python3 Tools/validate_packs.py raw/ --merge <game> --out Content/ --pack-size 250
```

Pass the model the list of answers/topics already used (PROMPT A, `AVOID`) so
batches do not converge on the same famous facts.

---

## PROMPT A — Generator (copy everything inside the box)

```text
You are a senior editor of a quiz for an exceptionally well-read adult: a
highly educated woman with deep knowledge of history, classical art,
literature, classical music, world culture and science. She is blind and
hears every word through a screen reader, so everything you write will be
SPOKEN ALOUD, never seen.

TASK
Write {BATCH_SIZE} items for the game "{GAME}" as a single JSON array.
Output ONLY the JSON array — no prose, no markdown fences, no comments.

ID SCHEME
ids are "{PREFIX}-{category-word}-{4-digit number}", numbered from {ID_START}
upwards, e.g. "{PREFIX}-music-{ID_START}". Every id must be unique.
Prefixes: timeline=tl, connections=cx, who_am_i=wa, trivia=tr, memory=mm.

CATEGORY MIX FOR THIS BATCH
{CATEGORY_FOCUS}
Allowed category values: visual_arts, music, literature, history, philosophy,
science, architecture, mythology, theatre, general.
Range widely across periods and civilisations: antiquity, the medieval
Islamic world, China, Japan, India, Persia, the Americas, Africa, as well as
Europe. No more than 40 % of items may concern Western Europe.

DIFFICULTY (integer 1–5)
1 = a cultured generalist knows it. 3 = a keen reader of history and the arts.
5 = a specialist would enjoy it. Aim for roughly 10 % 1, 20 % 2, 35 % 3,
25 % 4, 10 % 5. Never include children's trivia, pop culture, sport,
celebrity, or anything after 2000 unless it is a major scientific milestone.

ACCURACY — THE MOST IMPORTANT RULE
- Include only facts you are certain of and that a standard reference work
  (Grove, Britannica, Oxford reference works) would confirm.
- Avoid facts that sources dispute. If a date is contested, choose another
  event. When in doubt, leave it out.
- Dates before the Common Era use negative years (44 BCE → -44). There is
  no year 0.
- Do not invent quotations.

WRITING FOR THE EAR
- Plain, elegant English sentences. No abbreviations ("for example", not
  "e.g."), no symbols (&, %, /), no parentheses, no emoji.
- Spell regnal numbers in words: "Ptolemy the Fifth", "Louis the Fourteenth",
  "Rudolf the Second". A screen reader would say "Ptolemy V" as "Ptolemy vee".
- Write centuries as words: "the twelfth century".
- Keep each spoken string under 30 words; explanations under 60 words.
- Explanations must add something new and memorable — never merely restate
  the answer.

GAME RULES AND SCHEMA
{PASTE THE ONE SCHEMA BLOCK BELOW THAT MATCHES {GAME}}

DO NOT REUSE these answers, people or events already in the bank:
{AVOID}
```

### Schema block — timeline
```text
Each item: four events the player must put in chronological order.
{
  "id": "tl-history-0101",
  "category": "history",
  "difficulty": 3,
  "prompt": "One evocative sentence framing the set, without giving dates.",
  "events": [
    { "id": "a", "text": "Event description WITHOUT its year", "year": 1453, "month": 5, "day": 29, "dateLabel": "May 1453" },
    { "id": "b", ... }, { "id": "c", ... }, { "id": "d", ... }
  ],
  "explanation": "Why the order is as it is, or a striking connection between the events."
}
Rules: exactly 4 events with ids a–d, listed in SHUFFLED (not chronological)
order. month and day are integers or null. All four must have different
dates; events in the same year need months. Difficulty comes from closeness
of dates and from cross-domain sets (a premiere, a treaty, a discovery), not
from obscurity. dateLabel uses "BCE" for negative years.
```

### Schema block — connections
```text
Each item: four terms sharing one hidden thread; the player chooses the thread.
{
  "id": "cx-science-0101", "category": "science", "difficulty": 4,
  "terms": ["Yttrium", "Ytterbium", "Terbium", "Erbium"],
  "options": ["The true thread", "Plausible wrong thread", "Plausible wrong thread", "Plausible wrong thread"],
  "correctIndex": 0,
  "explanation": "How each term fits the thread."
}
Rules: the thread must be unambiguous once known, and no term may fit a
wrong option. Wrong options must be the same kind of answer and genuinely
tempting. Vary correctIndex across 0–3.
```

### Schema block — who_am_i
```text
Each item: clues revealed one at a time about a notable person.
{
  "id": "wa-music-0101", "category": "music", "difficulty": 3,
  "clues": ["most obscure clue", "...", "...", "...", "most revealing clue"],
  "options": ["Correct person", "Contemporary or rival", "Same field", "Same nationality"],
  "correctIndex": 0,
  "explanation": "One fascinating fact not already in the clues."
}
Rules: 5 or 6 clues, written in the first person, ordered from hardest to
easiest. The person's name, and their unique works' titles, must not appear
before the final clue. Each clue alone must be true and specific to this
person. Vary correctIndex across 0–3. Include women, and figures from
outside Europe, generously.
```

### Schema block — trivia
```text
{
  "id": "tr-literature-0101", "category": "literature", "difficulty": 4,
  "question": "A question that tests knowledge or reasoning, not trivial recall of a single number.",
  "options": ["Correct", "Wrong", "Wrong", "Wrong"],
  "correctIndex": 0,
  "explanation": "Context that makes the answer memorable.",
  "timeLimitSeconds": null
}
Rules: exactly one defensible answer. Wrong options from the same period,
field and type. Avoid "Which of the following" and negatives ("Which is NOT").
Vary correctIndex across 0–3.
```

### Schema block — memory
```text
Each item: a themed set of pairs; tiles are heard, not seen.
{
  "id": "mm-music-0101", "category": "music", "difficulty": 3,
  "theme": "Composers and their operas",
  "instructions": "Pair each composer with one of their operas.",
  "pairs": [
    { "a": { "spoken": "Leoš Janáček", "audioFile": null }, "b": { "spoken": "Jenůfa", "audioFile": null } }
  ],
  "explanation": null
}
Rules: 6 pairs per item, each matching unambiguous (no b-side could belong
to two a-sides). Every spoken string under 8 words.
```

---

## PROMPT B — Fact-checker (run on each batch)

```text
You are a meticulous fact-checker for a cultural quiz. Below is a JSON array
of quiz items. For each item, verify every factual claim: dates, names,
attributions, the correct answer, and that no wrong option is also correct.

Return ONLY a JSON array of objects for items with ANY problem:
{ "id": "...", "problem": "what is wrong", "confidence": "certain|likely",
  "fix": "the corrected value, or 'delete'" }
Return [] if every item is sound. Be strict: a disputed date or an
ambiguous answer is a problem.

ITEMS:
{PASTE BATCH}
```

## Useful CATEGORY_FOCUS values for 20 batches

1. Music, Baroque to Romantic · 2. Music, twentieth century · 3. Painting, Renaissance ·
4. Painting, modern · 5. Architecture worldwide · 6. Ancient history · 7. Medieval and
Islamic worlds · 8. Early modern history · 9. Nineteenth and twentieth century history ·
10. Literature in English · 11. French, Russian and German literature · 12. World
literature beyond Europe · 13. Philosophy · 14. Physics and astronomy · 15. Chemistry
and biology · 16. Mathematics and medicine · 17. Mythology and religion · 18. Theatre
and opera · 19. Cross-domain mix · 20. Specialist difficulty 4–5 mix
