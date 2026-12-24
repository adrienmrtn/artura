# Translation status

100 lessons (`selection.txt`) adapted from English into 30 languages. All of them pass `python3 build.py check <lang>` (structure identical to English, no empty string, no em dash, length limits, glossary file complete) and `python3 build.py merge <lang>` produces `build/<lang>/<slug>.json` (git-ignored, about 34 MB for the 2900 files).

Languages (folder = code): fr it es de pt (Brazilian, stored as `pt-BR`) pt-PT tr hr nb sv da pl ro nl el hu bg cs ru sl sk sr (Latin script) ar he fi et lt lv ja ko (Korean, added 2026-12-17) zh (Simplified Chinese, shipped as `zh-Hans`, added 2026-12-18); ko and zh are bundled only, not loaded in Supabase.

Files: `BRIEF.md` (rules), `TASK.md` / `GLOSSARY_TASK.md` (how one batch / one glossary is done), `<lang>/meta.json` (titles, artists, museums, movements: the glossary), `<lang>/lessons/<slug>.json`, `build.py` (extract / check / merge).

Verified: quiz answers, true/false values and zoom coordinates are identical to the English in all 2900 merged lessons.

## The app itself (done)
- Interface: every visible string goes through `L("English")` (`Artura/Core/Localization.swift`), 550 keys, translated in `app/<lang>/ui.json`, built into `Artura/Resources/<code>.lproj/Localizable.strings` (+ a copy in `ArturaWidget/`). The app follows the iPhone language, or Settings > Artura > Language.
- Bundled content (onboarding, widget, first lessons): `app/<lang>/content.json` -> `Artura/Resources/content.<code>.json`.
- Catalog: the 100 translated lessons are bundled (`Artura/Resources/lessons.<code>.json`, about 1 MB per language). In a language other than English the app shows only those 100 artworks, with translated titles, movements, lessons, quizzes and true/false (`TranslatedCatalog` in `Models.swift`). Works offline, does not need Supabase.
- Rebuild after any change: `python3 catalog/translations/app/app.py extract`, translate new keys, `check`, `build`.
- Not compiled here (no Xcode on Linux): only a syntax check was run. Build in Xcode before release.

## Supabase (project "Artura"): LOADED
- Migration `supabase/migrations/20261122120000_translations.sql` applied. Six `*_translations` tables, language codes as in iOS (`fr`, `pt-BR`, `sr-Latn`...).
- Loaded on 2026-11-22: 29 languages x 100 lessons (2900 lessons, 49039 blocks, 15892 quiz questions, 8700 facts, 841 movement rows); quiz answers and block types checked against the English.
- Loaded through a temporary Edge Function `import-translations`, now replaced by a disabled version (returns 410; can be deleted in the dashboard). To reload: redeploy a loader (see `app/load_supabase.py`) and call it.
- The app reads these tables (`RemoteCatalog.translations`, `translatedLesson`): titles, movements and true/false come from Supabase when online, the bundled files are the offline fallback, and a lesson translated in the database but not bundled is downloaded when opened.

## Language choice in the app
- Welcome screen: native menu (globe) to switch language. Second screen of the onboarding: "Which language?", full list.
- The switch is immediate (`AppLanguage.set`) and kept for the next launches (it writes `AppleLanguages`). The widget follows the iPhone / Settings language (no app group to share the choice).

## Known loose ends
- Source inconsistencies in the English lessons, reported by translators and translated as written (Marc "two details" for three spots, Creation of Adam "three places" for four, Las Meninas nine vs eleven figures, Jonghelinck spelling, Bosch "strawberry" (madroño), Seurat/Gauguin "three kinds"/"two directions" line counts, Cezanne "five versions"). Worth fixing in the English first, then re-propagating.
- Quotation marks: pt-PT normalised to « »; Latvian lessons mix „ “ and “ ” (not normalised).
- Titles chosen by translators from memory (not looked up) in every glossary: a native review of `<lang>/meta.json` is advisable before release.

## Beyond the first 100: written from a detailed plan (started 2026-12-24)
- Method: `plans/<slug>.txt` (one detailed plan per lesson, in English notes, used by every language), `plans/BRIEF_WRITE.md` (the author never sees the English lesson), then a comparison of the facts with the English. Tool: `plans/plan.py build | check <lang> <slug>`.
- Batches: `plans/batches/<batch>` (5 lessons each, most opened first). Two passes per language: author (`plans/TASK_WRITE.md`), then a separate reviewer who compares with the English (`plans/TASK_REVIEW.md`). Titles and museums in `plans/meta/<lang>.json`.
- p01 done in all 31 languages: `riace-bronzes`, `michelangelo-the-last-judgment`, `manet-a-bar-at-the-folies-bergere`, `millet-the-angelus`, `gogh-self-portrait-with-bandaged-ear`.
- p02 done in all 31 languages: `marc-the-yellow-cow`, `younger-portrait-of-henry-viii`, `heda-still-life-with-a-gilt-cup`, `boucher-madame-de-pompadour`, `gan-night-shining-white`.
- p03 done in all 31 languages: `stella-brooklyn-bridge`, `vermeer-young-woman-with-a-water-pitcher`, `equestrian-statue-of-marcus-aurelius`, `wilton-diptych`, `goes-portinari-altarpiece`.
- p04 done in all 31 languages: `hiroshige-naruto-whirlpool-awa-province`, `ingres-the-turkish-bath`, `monet-bridge-over-a-pond-of-water-lilies`, `delacroix-women-of-algiers-in-their-apartment`, `turner-the-slave-ship`.
- p05 done in all 31 languages: `angelico-the-annunciation`, `malevich-suprematist-composition-white-on-white`, `xi-old-trees-level-distance`, `cezanne-boy-in-a-red-waistcoat`, `delaroche-the-execution-of-lady-jane-grey`.
- p06 done in all 31 languages: `duccio-madonna-and-child`, `mondrian-the-gray-tree`, `asselijn-the-threatened-swan`, `bastien-lepage-joan-of-arc`, `blake-newton`.
- To fix in the English: `wilton-diptych` says each panel is "barely larger than a sheet of office paper"; it is 53 x 37 cm, a little larger than an open magazine. `delaroche-the-execution-of-lady-jane-grey` says the cushion "waits for her knees"; she already kneels on it. `hiroshige-naruto-whirlpool-awa-province` says "near on top of far" (text and quiz); on the sheet the far is above the near. `malevich-suprematist-composition-white-on-white` says the upper edge "climbs to the top and right"; it slopes down to the right, and it is the square that sits near the top right. The plans have the right version.
- p07 done in all 31 languages: `klimt-judith-and-the-head-of-holofernes`, `raphael-the-transfiguration`, `rodin-the-kiss`, `botticelli-primavera`, `courbet-sleep`.
- p10 done in all 31 languages: `athenodoros-laocoon-and-his-sons`, `bosch-ship-of-fools`, `bronzino-portrait-of-a-young-man`, `bronzino-venus-cupid-folly-and-time`, `cot-springtime`.
- To fix in the English (found while planning p12): `modigliani-jeanne-hebuterne`: her suicide is told with method and place: say only that she took her own life; she wears a chemise and a dark skirt, not a dress; it is her upper arm that lies on the chair back. `klimt-mada-primavesi`: no hand is seen on the hip; the wall stops about halfway, not below the middle. `hiroshige-night-snow-at-kambara`: both feet of the man in blue are on the ground; the yellow coat is not the only warm colour. `monet-the-japanese-footbridge`: the reeds are near the middle, not under the highest point of the arch. The plans have these right.
- For a native check (p10): the title words for "Folly" and "Ship of Fools"; the Dickens line (own wording, no quotation marks) in every language; nl mixes "Victoriaans" and "victoriaans"; pt-PT mixes "Médici" and "Médicis"; lt mixes "Mediči" and "Medičiai".
- p09 done in all 31 languages: `schiele-seated-woman-with-bent-knee`, `veronese-the-wedding-at-cana`, `aivazovsky-the-ninth-wave`, `alma-tadema-the-roses-of-heliogabalus`, `altdorfer-the-battle-of-alexander-at-issus`.
- To fix in the English, first: `cot-springtime`: gives the couple's age ("about fifteen") and describes the girl's legs through her dress: take both out; the feet are not hooked together. `bronzino-venus-cupid-folly-and-time`: take out the lines about the pose of Cupid's body (a child); five other figures, not six; Venus's eyes are open; the bells and the thorn are on the same foot. The plans leave all this out.
- To fix in the English (found while planning p11): `goya-saturn-devouring-his-son`: "His left thigh" is at the left of the picture, so it is his right; the feet are not "cut off by the frame"; the hair does not reach the top edge; the other murals were on two floors, not all around this one; Rubens's Saturn was brutal, not "polite"; the teaser states the dining room as fact. `elder-landscape-with-the-fall-of-icarus`: the teaser says nobody looks up, but the shepherd does. `friedrich-the-monk-by-the-sea`: the monk's head stays below the horizon. `gogh-self-portrait-1887`: he did not turn up "at Theo's door". `gogh-irises`: a second, half-white iris stands at the far right, so say "all white" in the quiz. The plans have these right.
- For a native check (p08, p09): the Courbet title ("demoiselles") in most languages; the term for "world landscape"; the "marbellous" pun; "master of the feast" against the usual Bible wording; ro "glasiu" here and "glazuri" in the Arnolfini lesson.
- p08 done in all 31 languages: `courbet-young-ladies-on-the-banks-of-the-seine`, `david-the-death-of-socrates`, `gogh-almond-blossom`, `monet-poppy-field`, `pissarro-boulevard-montmartre-at-night`.
- To fix in the English: `monet-poppy-field`: "There is no face at all" about the child: eyes and mouth are visible on the image; and some poppies do have a dark centre. `aivazovsky-the-ninth-wave`: "painted far from any wave" and "or even by the sea": he lived in Feodosia, by the sea, from the 1840s; and red caps are visible besides the red cloth. `alma-tadema-the-roses-of-heliogabalus`: seven people at the high table, not six. `altdorfer-the-battle-of-alexander-at-issus`: the sky is a little more than a third of the panel, not nearly half. The plans have the right versions.
- To fix in the English: `courbet-young-ladies-on-the-banks-of-the-seine`: the friend under the wide hat is called "blonde" (twice or more), but her hair is brown on the image. The translations leave the colour out.
- To fix in the English: `gogh-almond-blossom`: the letter could not come on January 31, the day the baby was born; and Van Gogh died almost six months after the birth, not five. The plan has the right version.
- To fix in the English: `courbet-sleep` gives the dark-haired woman the "cooler, paler" skin and the redhead the warmer one; it is the reverse in the picture. `rodin-the-kiss`, spot "Her feet": the foot tucked in behind belongs to him; her other foot hangs down at the left. The plans have the right version.
- To fix in the English: `asselijn-the-threatened-swan` says the inscriptions are in white paint, "pale letters"; they are dark. `bastien-lepage-joan-of-arc` says Joan's hand closes on / grips the leaves; it is open, fingers spread. The plans have the right version.
- To fix in the English: `riace-bronzes` says "the opposite shoulder drops" (text and quiz); it is the shoulder above the raised hip, as in the plan. To confirm in Latvian: "Siksta kapela" instead of "Sikstas kapela" (glossary and 4 lessons in the app). To confirm in Serbian: "Lokvanji" instead of "Lopoči" for `monet-water-lilies` (title and lesson, in the app); the new Monet lesson uses "lokvanj".
- Not in the app and not in Supabase yet: these slugs are not in `selection.txt`. Not read by a native speaker.
