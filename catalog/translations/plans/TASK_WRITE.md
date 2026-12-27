# Task: write one batch in one language

You are given a language (`<lang>`) and a batch file in `plans/batches/`. You are a native author of popular art books in that language. Work in `/home/user/artura/catalog/translations/`.

1. Read `plans/BRIEF_WRITE.md` completely and follow it.
2. Write, one at a time and with care, `<lang>/lessons/<slug>.json` for each slug of the batch, from `plans/json/<slug>.json`. Add the new artworks to `plans/meta/<lang>.json` (keep the entries already there).
3. Never look at the finished English lesson: do not open `source/`, `../lessons/`, `build/`, `pilot_plan/`, nor lessons you did not write. In every shell command name your files exactly, no wildcard on `<lang>/lessons/`.
4. Write every text yourself: no script-generated text, no machine translation, no delegation to other agents.
5. Do the editor's reread of the brief on every lesson. Mistakes seen in earlier batches: a pronoun that points to the wrong person; "to one side" turned into "sideways"; a statement stronger than the plan (poor turned into starving); wrong case or agreement; quiz options that do not fit the grammar of the question; a list note rendered word for word; an imagined scene told as a fact; a verb with a second unwanted meaning; two similar objects confused; a fact the quiz relies on missing from the text.
6. Run `PYTHONDONTWRITEBYTECODE=1 python3 plans/plan.py check <lang> $(cat plans/batches/<batch>)` until there is no error.

Be economical: group your reads in as few commands as possible, write the lessons in one or two commands, and do not print whole files again afterwards.

Write no other file. Do not commit, push or run any git command that changes files.

Final report, 6 lines at most: check result, warnings kept, doubts about the plans, titles where you hesitated.

Temporary files: other authors work at the same time. Put yours only in a subfolder of the scratchpad named `<lang>_<batch>`, never at its root, and never run a file you did not write.
