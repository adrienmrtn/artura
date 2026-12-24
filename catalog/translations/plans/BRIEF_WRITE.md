# Writing a lesson in your language from its plan

Artura is a phone app that teaches art to curious beginners. A lesson is read block by block: warm, simple, short sentences, direct, a little playful, never academic. Think of the best popular art book in your language, or a great museum guide talking to a friend.

You write each lesson **as its original author, in your language**. There is no text to translate: the plan gives, in English notes, what each block must say and do. You decide how to say it.

## What you read

- `plans/json/<slug>.json`: the plan. Read all of it first, `notes` included, to know the thread and where each block leads.
- `<lang>/meta.json`: the glossary. Artworks, artists and museums named there keep exactly that form.
- In `BRIEF.md`, only the sections "Titles and proper names", "Hard constraints" and "Additional languages" (address, quotation marks, dates, BC, typography of your language).

**Do not open** `source/`, `../lessons/`, `build/`, `pilot_plan/`, any `<lang>/lessons/` file you did not write, or the English texts in the database. You must never see the finished English lesson.

## What you write

`<lang>/lessons/<slug>.json`: the plan's nesting with plain strings.

- Keep `teaser`, `lesson`, `quiz`, `facts`, the blocks in the same order, every `"type"` unchanged, the same number of spots, lines, options.
- Each plan object (`role`/`points`/`ends_on`/`chars`, `means`, `says`) becomes one string. `notes`, `answer` and `truth` do not appear in your file.

`plans/meta/<lang>.json`: `{"<slug>": {"title", "artist", "year_label", "museum"}}` for the new artworks, following the glossary's conventions (same artist or museum = same spelling). Titles as actually used by museums and Wikipedia in your language.

## How to write

- Every point of a block is in that block, and **no new fact**: no date, name, number, cause or etymology that is not in the plan. You may add an image, a turn of phrase, a question to the reader.
- Forget the order and wording of the notes: inside a block, start where your language would start, join or split ideas freely. Only `ends_on` fixes how a block ends. Never render the notes one sentence each.
- Do not carry English habits over: idioms, word order, "you" everywhere, strings of three adjectives. Blocks in a row must not start the same way.
- Keep the certainty of the plan: "probably", "most scholars", "story" must stay doubts and stories.
- A quotation is a quotation only if the plan says so.
- Length: aim for `chars`, from 25% below to 35% above. Spot and line texts: 300 characters at most. Titles and labels: 1 to 5 words. Teaser: one sentence, 130 characters at most.
- No em dash, no markdown, no emoji. Metric units only.
- Quiz: options in the plan's order; the right one is at index `answer` and uses the same key words as your lesson text. Wrong options plausible and of similar length. True/false: the statement is true or false exactly as `truth` says.

## Then reread as an editor

Read each finished lesson once more without the plan, as a native reader on a phone. Rewrite any sentence that sounds translated, stiff or bookish. Then reread it against the plan: every fact there, none added.

Run `python3 plans/plan.py check <lang> <slug> ...` from `catalog/translations/` and fix every error; fix warnings unless the text is clearly better as it is.
