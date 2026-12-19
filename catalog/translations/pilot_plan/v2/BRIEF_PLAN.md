# Writing a light lesson plan (pilot v2)

Pilot v1 (`../RESULTS.md`) gave one note per English sentence, in the English order: the French authors rebuilt the English skeleton and the result stayed close to a translation. A v2 plan gives each block only **its job and its facts**. Everything else (the hook, the order of ideas, the rhythm, the images, the jokes) is left to the native author, who never sees the English.

## Format

`v2/plans/<slug>.json`, same nesting as `../../source/<slug>.json` (same blocks, same order, same number of spots, lines, quiz questions, options and facts). Every string becomes a plan:

- Each text (block text, spot or line text, teaser): `{"job": ..., "facts": [...], "must_end_on": ..., "chars": N}`
  - `job`: one short line on what the block does for the reader ("hook: make them doubt what they see", "reveal the trick", "send the eye to the background"). Not a summary of the English.
  - `facts`: only the hard content a reader must take away: names, numbers, dates, places, what is visible where, cause and effect. **At most 4 items per block**, as data or keywords, never sentences ("smile: mouth + eye corners left blurred (sfumato)", "Louvre theft 21 Aug 1911, Vincenzo Peruggia"). Merge, compress. Drop anything that is only English phrasing, rhetoric or an image: the author will find their own.
  - List the facts **by importance**, not in the order the English gives them.
  - `must_end_on` (optional, rare): only when the end of the block carries the lesson (a reveal, a question the next block answers). Say what, not how.
  - `chars`: the length of the English text, as a target.
- Spot titles and line labels: `{"means": ...}`, 1 to 4 words in the final text.
- Quiz question: `{"asks": ..., "options": [meaning of each option, same order], "answer": index, "key_term": ..., "explanation": [facts]}`. The `key_term` must be one of the block facts so it appears in the lesson.
- True/false fact: `{"claim": ..., "truth": true|false, "explanation": [facts]}`.
- Top level `"thread"`: one sentence on the arc of the whole lesson (the question it opens and where it lands). Top level `"notes"` (optional): anything the author must know (a fact that must stay in a given block because a quiz asks about it, an English-only pun to drop).

## Rules

- Only facts that are in the English lesson. Do not add, do not drop a fact that a quiz, a true/false or a later block relies on, do not correct (report doubts in `notes`).
- When in doubt whether something is a fact or a flourish, it is a flourish: leave it out.
- No English sentence, half-sentence or idiom anywhere in the plan.
