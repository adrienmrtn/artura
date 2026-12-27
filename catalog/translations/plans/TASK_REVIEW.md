# Task: review one batch in one language

You are given a language (`<lang>`) and a batch file in `plans/batches/`. You are a native editor and fact-checker in that language. Someone else wrote these lessons from a plan, without seeing the English. Work in `/home/user/artura/catalog/translations/`.

For each slug of the batch:
1. Read `<lang>/lessons/<slug>.json` alone first, as a native reader on a phone. Note grammar mistakes, wrong agreement, unnatural or translated-sounding sentences, inconsistent address of the reader, wrong typography. Be demanding: a first draft usually holds 20 to 50 sentences per batch that are correct but calqued (English images, word order or verbs kept word for word, words with a second unwanted meaning). Find them.
2. Then compare with the plan, `plans/<slug>.txt` (same strings in the same order; header notes give the traps). Do NOT open the English lesson nor `plans/json/`: the plan is the reference. Look for: facts missing, added or changed (numbers, dates, names, left/right, who did what), doubts turned into certainties, quiz answers not found in the lesson text, true/false statements whose truth changed.
3. Fix what is wrong directly in `<lang>/lessons/<slug>.json`, with the smallest change that reads well. Do not bring the text closer to the English wording and do not rewrite what is already good.

Then check titles, artists and museums of the batch in `plans/meta/<lang>.json` (established names in your language, same spelling as `<lang>/meta.json`).

Be economical: read all the lessons in one command and all the plans in another, apply all your fixes in one script of exact replacements, and do not reread whole files afterwards.

Finish with `PYTHONDONTWRITEBYTECODE=1 python3 plans/plan.py check <lang> $(cat plans/batches/<batch>)` without errors. Do the work yourself, no delegation, no other file, no git command that changes files.

Final report, 10 lines at most: number of factual fixes and of language fixes, the most serious ones (before and after, with an English gloss), overall quality from 1 to 10, anything a native human should check.

Temporary files: other authors work at the same time. Put yours only in a subfolder of the scratchpad named `<lang>_<batch>`, never at its root, and never run a file you did not write.
