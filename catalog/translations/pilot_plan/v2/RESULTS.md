# Pilot v2 result: French written from a light plan (2 lessons)

Same two lessons as v1 (`vinci-mona-lisa`, `seurat-a-sunday-on-la-grande-jatte`). Plans with only a job and at most 4 facts per block, listed by importance (`plans/`); French written from the plan alone (`fr/lessons/`). Both pass `check.py --v2`.

## Blind comparison

One editor agent read the three French versions anonymised (current translation, v1, v2), ranked the style before reading the English, then checked the facts against the English.

| Lesson | Current translation | v1 (detailed plan) | v2 (light plan) |
|---|---|---|---|
| Mona Lisa | 8/10, no error | **8.5/10**, no error | 6.5/10, 5 errors |
| Grande Jatte | 8/10, no error | **8.5/10**, one number dropped | 6/10, 6 omissions or changes |

- v1 ranked first in both lessons, a little ahead of the current translation ("small gap": better rhythm and a few good finds, `à ta droite` clearer).
- v2 is the shortest and the liveliest, but the freedom costs accuracy: wrong facts (age, "de face" for a three-quarter view, an invented etymology), facts dropped, "nous" instead of "tu", a sentence that betrays translation ("En français, pêcher et pécher…"), quiz answers too easy to guess.
- Word overlap with the current translation: v2 84 to 86 %, v1 85 to 89 % (same counting for both).

## Conclusion

Writing from a plan does not clearly beat the current translations, which are already adaptations. Loosening the plan makes the text freer but less reliable; a detailed plan gives text marginally better than the current one, for twice the work (plan + writing). Not worth redoing the catalogue this way.

Source issue confirmed again: the Grande Jatte quiz asks where the monkey is ("lower right"), which the English lesson never says.
