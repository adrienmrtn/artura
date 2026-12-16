# Writing a lesson plan (pilot)

A plan is the skeleton of one English lesson: what each block must say and do, in notes, with no finished sentence. Native authors then write each language from the plan alone, without ever seeing the English text. The goal: lessons that read as if they were written in that language, not translated from English.

## Format

`plans/<slug>.json`, same nesting as `source/<slug>.json` (same blocks, same order, same number of spots, lines, quiz questions, options and facts), but every string is replaced by a plan:

- Each text (block text, spot or line text, teaser): `{"role": ..., "points": [...], "ends_on": ..., "chars": N}`
  - `role`: what the block does in the lesson (hook, explain, reveal, set up the next block, punchline...).
  - `points`: the facts and ideas to convey, as short notes. Numbers, names, dates exactly. No English phrasing to copy: write "canvas 2 x 3 m; Chicago; nearest figures ~ viewer's height", not the English sentence.
  - `ends_on` (optional): how the block must end when it matters (a question, a cliffhanger, an invitation to look somewhere).
  - `chars`: target length in characters, from the English (the writer may go 25% above or below).
- Spot titles and line labels: `"title"` / `"label"` become `{"means": ...}`, 1 to 4 words in the final text.
- Tour, find and lines blocks keep their `"type"`; their intro text is a plan like any other.
- Quiz question: `{"asks": ..., "options": [meaning of each option, same order], "answer": index, "key_term": ..., "explanation": [points]}`. The `key_term` must appear in the lesson text with the same wording as in the right option.
- True/false fact: `{"claim": ..., "truth": true|false, "explanation": [points]}`.

## Rules

- Only facts that are in the English lesson. Do not add, do not drop, do not correct (report doubts in `notes`).
- Keep the order of the blocks and, within a block, the order of ideas only when it matters (a reveal, a punchline). Otherwise say nothing: the writer chooses.
- Write what is English-specific as an instruction, not as content: "imperial units: drop", "the English explains a French pun: a French writer can use it directly".
- A top-level `"notes"` list may hold anything the writer must know about the whole lesson (tone, the thread that runs through it, the question the last block answers).
