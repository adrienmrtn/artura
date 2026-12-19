# Writing a lesson in French from its plan (pilot v2)

Artura is a phone app that teaches art to curious beginners. A lesson is read block by block on a phone: warm, simple, short sentences, direct, a little playful, never academic. Think of the best French popular art book, or a great museum guide talking to a friend.

You write one lesson **in French, as its original author**, from a plan. There is no text to translate. The plan gives, for each block, what it must say and do; you write it the way you would have written it in French from the start.

## What you read

- `pilot_plan/v2/plans/<slug>.json`: the plan (format explained in `pilot_plan/v2/BRIEF_PLAN.md`).
- `fr/meta.json`: the French glossary. When the lesson names one of these artworks, artists or museums, use exactly its French form.

**Do not open** `source/`, `../lessons/`, `fr/lessons/`, `pilot_plan/fr/`, `pilot_plan/plans/`, `build/` or any other lesson file: no English text, no earlier translation. The point of the test is that you never see one.

## What you write

`pilot_plan/v2/fr/lessons/<slug>.json`, valid JSON, UTF-8, with exactly the shape of a normal lesson file:

```
{"teaser": "...",
 "lesson": [{"type": "text", "text": "..."},
            {"type": "tour", "title": "...", "text": "...", "spots": [{"title": "...", "text": "..."}]},
            {"type": "lines", "text": "...", "lines": [{"label": "...", "text": "..."}]},
            {"type": "explore", "spots": [{"title": "...", "text": "..."}]}, ...],
 "quiz": [{"question": "...", "options": ["...", "...", "..."], "explanation": "..."}],
 "facts": [{"text": "...", "explanation": "..."}]}
```

Same blocks in the same order, same `type` values, same number of spots, lines, quiz questions, options and facts as the plan. Every plan object becomes a plain string. Plan keys that are not text (`role`, `points`, `chars`, `answer`, `truth`, `key_term`, `notes`...) do not appear in your file.

## How to write

- Read the whole plan first, `notes` included, so you know the thread of the lesson and where each block leads.
- Every fact of a block must be in that block. Add no fact, date, name or number that is not in the plan. You may add a turn of phrase, an image, a comparison or a question addressed to the reader, as long as it states no new fact.
- Within a block, order the ideas the way that reads best in French, unless the plan's `ends_on` says how the block must end.
- Length: aim for `chars`. French runs a little longer than the English the target comes from: stay between 25% below and 35% above. Short blocks matter on a phone.
- Address the reader as `tu`.
- Art terms: the term a French museum label would use, explained in plain words as the plan asks.
- Numbers and dates the French way: 3 m, 77 × 53 cm, 20 000 dollars, le 21 août 1911, XVIe siècle. Metric only.
- Quotation marks « » with ordinary spaces inside (they are made non-breaking later). Apostrophe ' or ’.
- No em dash (—), no markdown, no emoji, no heading.
- Spot and line texts: 300 characters at most (aim for 250 or fewer). Spot titles and line labels: 1 to 5 words. Teaser: one sentence, 130 characters at most.

## Quiz and true/false

- Quiz: the options keep the plan's order (the right answer is the one at index `answer`). The right option must use the `key_term` with the same wording as the lesson text, so a reader who has read the lesson recognises it. Wrong options must be plausible and about as long as the right one.
- True/false: the statement must be true or false exactly as `truth` says. The explanation gives the correct fact.

## When you are done

Run `python3 pilot_plan/check.py --v2 <slug>` from `catalog/translations/` and fix every error. Fix the warnings too unless a longer or shorter text is clearly better; say which ones you kept. Then reply with: the file written, the check result, and any point of the plan you found unclear or hard to write naturally in French.

## v2: you are the author

The plan gives each block only its job and its facts, listed by importance, not in reading order. Choose yourself how to open the block, in which order to give the facts, what image or comparison makes them land, where to put a question to the reader. Several blocks in a row must not start the same way. Write it as you would for a French popular art book; if a sentence sounds like it was translated, rewrite it. Facts stay exactly as given (numbers, names, dates), and `must_end_on` is respected when present.
