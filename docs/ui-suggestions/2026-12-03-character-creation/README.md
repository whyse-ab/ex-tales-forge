# Character creation: the opening page

2026-12-03. Docs only. Slick's design for Case's plan, on top of the [Direction C build](../2026-12-02-direction-c-build/README.md) (slices 1-5 merged).

Fredrik wants creating a character to feel as elegant as the UI looks: opinionated, built to his taste, not tuned for every user. He also wants backstories and portraits. Levers stay few: personality is OCEAN only, and there is one model, GameCharacter.

## In short

1. Creation becomes one manuscript page that fills with ink in four moments: Name, Origin, Temperament, Backstory. No steps bar, no numbers.
2. It ends on the finished opening page and one button, "Begin the tale". That page becomes page one of the story.
3. Stats, skills and class are no longer asked. Origin picks them, using the code that exists today (see "Where the code pushes back").
4. The backstory is three one-line answers, drafted into about 120 words by the GM, editable, or written by hand.
5. The portrait is the initials seal. A generated portrait is opt-in and ships last, after we know what one costs. **The price of an image is not in the repo, so it is unknown.**

## Today's flow, from the code

`TalesForgeWeb.CreateCharacterLive` at `/new/:adventure` (two adventures: Tin Valley, Crossroads Hamlet). It uses the plain app layout, so it sits outside the manuscript skin.

1. **Origin step:** pick a creation model (point buy, 4d6 dice with one re-roll, or "describe your character"), then a race (6), a class (7, "none" included) and a past occupation (12 choices).
2. **Stats step:** a 75-point buy over six stats (3-18 each), or the dice roll, plus the race bonus picks (Human: any two stats, Elf: INT or WIS).
3. **Skills step:** a skill budget (125 points in `creation.json`, levels in steps of 5), at least 5 skills, up to 2 signature skills, and a "suggest" button.
4. **Name step:** a typed name (required, 40 characters), a summary of stats and skills, "Begin adventure".
5. **Description path:** replaces steps 1-3. The player writes text, the AI asks at most 2 questions, then labels race, class, occupation and stats; the player approves the draft. One or two AI calls (`FromText`), logged as `character_text`.

Required to start: a name, legal stats and race picks, at least 5 skills within budget, and an approval on the description path. Nothing else is asked.

**What the GM uses later:**
- The GM prompt sees only the name and race (`Context.character_sheet/1`, a `:session` section in the cached prefix).
- Stats and skills feed the dice rules (for example CON sets the wound limit).
- Kit and coins feed inventory and trade.
- OCEAN, Maslow and concerns are derived at the end by `Defaults.derive/3` from race, occupation and a seed (5, plus offsets, plus -1 to +1, clamped 1-10). They are stored, but I found nothing that puts the player's OCEAN or class into a prompt. NPC reactions do read NPC OCEAN.
- `standing`, `occupation` and `seniority` are fixed inputs (commoner, adventurer, apprentice). The screen's "Coming later" line promises Background, Standing, Origin, Personality & concerns and AI assist. Nothing built them.
- The draft is kept server-side only after a dice roll or an AI draft (`CharacterDrafts`).

## 1. The opening page: four moments

![Temperament moment, 390 px (example)](temperament-390.jpg)
![Temperament moment, 1280 px (example)](temperament-1280.jpg)

One parchment page. Each moment writes onto it and stays. The player never sees a form or a step count; the four small-caps words at the top are a folio, not a wizard.

1. **Name.** "Here begins the tale of ____." One quill line. "Suggest a name" is optional and draws from the world's naming lists. Needed: a name. Everything else has a default.
2. **Origin.** At most 4 small illuminated choices, each with one line of lore. They come from the world, not from a global list.
3. **Temperament.** Five paired prose scales, centred by default (for example guarded to trusting, careless to careful). A live sentence rewrites as you move them: "She trusts slowly and plans everything." No numbers. "Leave it to fate" sets all five.
4. **Backstory.** Section 2.

![The finished opening page, 390 px (example)](opening-390.jpg)
![The finished opening page, 1280 px (example)](opening-1280.jpg)

The page ends with a drop cap, the name, the seal or portrait, and the backstory paragraph. One button: "Begin the tale". Stats and skills show on the character sheet afterwards, where slice 4 already puts them.

Phone rules: one column, scales stack with the track under its two words, tap targets at least 44 px, the button is full width at the bottom. The mockups use the merged tokens (`assets/css/manuscript.css`) and `c-common.css`; every name and sentence in them is an example.

## 2. Backstory, both ways

1. **Default: three one-line prompts.** "Where were you raised?", "What did you lose?", "What do you want?"
2. **The GM drafts about 120 words** in the manuscript voice, from those answers, the origin and the temperament sentence. This is a prose call, which `docs/call-types.md` allows to be an LLM. It must not return stats or other structured fields.
3. **The player can edit inline, or "Redraft"** (at most 2). A link, "Write it myself", opens a blank page and skips the prompts.
4. **Stored on GameCharacter** as text plus the three answers. A new section in the GM prompt carries the backstory and the temperament sentence (section 5, slice 3).

Example paragraph (an example, not game data), for Maren Voss, valley-born, answers "the smelters of the high valley / my brother / who signed the order":

> Maren Voss was raised among the smelters of the high valley, where every child learned to read a furnace before a book. She trusts slowly and plans everything; it is how the village taught her to keep what little it had. Three winters ago the lower shaft took her brother, and with him the only voice that ever made her laugh at herself. Men who did not look her in the eye sealed the shaft. She keeps the lamp he left her, unlit, and one purpose beside it: to learn who signed the order, and what they were so careful to bury.

Cost of one draft: one prose call. It has no session yet, so only the day cap sees it, like `character_text` today. Its price is whatever the text model bills; I did not measure it.

## 3. Portraits

1. **The seal is the default.** Free, instant and consistent. It is slice 5's initials seal (`npc_initials/1`), now shown for the player's own character too.
2. **"Commission a portrait" is opt-in:** one per character plus one redo, in one house style (ink wash or woodcut on parchment), built from origin and backstory. It counts against the day cap. When the cap is hit, the seal stays and the button says why.
3. **Ship order:** seal and backstory first. Measure the real cost of one portrait. Only then turn on commissioning behind a flag.

**Cost facts, from the code:**
- `AI_CAP_DAY_USD` is read in `config/runtime.exs` and stored in micro-USD. Unset means off. The day starts at midnight Stockholm time and counts every call, bots included (`AICalls.check_spend_caps/3`).
- `docs/hobby-mode.md` decides on `AI_CAP_DAY_USD=5` for prod, but setting it needs Fredrik's go. `docs/fly-secrets.md` and `hobby-mode.md` both say it is not set on prod today. I did not check live Fly secrets, so treat the cap as **possibly off**.
- Spend is tracked as one `ai_calls` row per call. The provider-billed cost wins when present; otherwise `:llm_prices` in `config/config.exs` is used. That table has four text models and **no image model**.
- There is no image-generation code in `lib/`. `portrait_url` exists only for NPCs: `nil` in the defaults, read by `Roster` and `Cast`, written by nothing. The `characters` table has no such column. The old Supabase app used `grok-imagine-image` (`docs/character-creation-port.md`); no price is recorded there either.
- **Risk:** a call with an unknown price records a null cost, which sums as 0. A portrait call that returns no billed cost would never trip the cap. Commissioning must refuse to run unless it can record a cost, and must call `check_spend_caps` itself.

## 4. What to cut from today's flow

| Today | Verdict | Why |
| --- | --- | --- |
| Creation model choice (3 models) | Cut | One path, one taste. |
| Point buy (75 points) and 4d6 dice with a re-roll | Cut | Numbers are not a moment of the page. Stats come from origin. |
| Race bonus picks | Move to GM-derived | `suggest` already picks them from the best stats. |
| Class (7) | Move to GM-derived | The origin names it. The sheet still shows it. |
| Past occupation (12) | Move to GM-derived | The origin names it. It already sets skills and OCEAN offsets. |
| Skills step (budget, signature skills, suggest) | Move to GM-derived | `suggest_skills/1` gives a legal spread. The sheet shows it. |
| Description path and AI approval | Cut | The backstory prompts replace it, and `character_text` calls stop. |
| Race (6, global) | Keep, as part of origin | Origins are authored per world and map to a race. |
| Name | Keep | The only thing the page truly needs. |
| OCEAN, derived by seed | Keep as "Leave it to fate" | Same function, now the default. The player can set it. |
| Step bar and "Coming later" line | Cut | Four moments on one page. |
| "Your first character is free" badge | Keep, off this page | It is on the home page (`home_live.ex`) as well. |
| Standing, seniority | Keep fixed | Nothing asks them; no reason to start. |

## 5. Data: GameCharacter

1. `backstory`: text. New.
2. `backstory_prompts`: map of the three answers. New.
3. `ocean`: **already exists** (embedded, five traits, 0-10). Only its source changes: the player's scales, not a seed. No migration.
4. `portrait_url`: string. New. NPCs keep it in `definition` today; the player's goes in a column, and `to_sheet/1` must carry it.

Nothing else. Origins are world content (up to 4 entries, each naming an existing race, class and occupation plus one lore line) in the pack's `character_defaults.json`, not a GameCharacter field. Old drafts in `CharacterDrafts` need an `upgrade/1` step for any new `Draft` field.

## 6. Slices, smallest first

Each is safe alone behind a flag. I suggest `UI_MANUSCRIPT` for the skin (as merged) plus one new flag, `OPENING_PAGE`, for the new flow. With it off, `/new/:adventure` is today's screen.

1. **The page frame.** The creation route renders in the manuscript layout with the Name moment only, then hands over to today's steps. Display only.
2. **Temperament.** The five scales and the live sentence. Writes `ocean`. "Leave it to fate" calls today's derive.
3. **Backstory, written by hand.** Adds `backstory` and `backstory_prompts` (migration), and the GM prompt section. This changes the cached prefix, so golden fixtures change in their own commit.
4. **Origin.** Pack content plus the four choices. Now the old Stats, Skills and class steps can go. Persona runner and tests use the same `CharacterCreation` functions, so they keep working.
5. **GM-drafted backstory.** The prose call, Redraft and the cap behaviour.
6. **The finished page and "Begin the tale".** The drop cap, the seal for the player, page one of the story.
7. **Commission a portrait.** Last, flagged, and only after we measure one image.

## Where the code pushes back

1. **"The GM derives stats and skills" cannot mean an LLM.** `docs/call-types.md` says structured output from an LLM is a smell. In practice they come from `suggest`/`Defaults.derive` (Elixir, free) with the origin's race, class and occupation. Backstory and OCEAN do not change the numbers in this version. A later Jev read of the backstory could.
2. **Stats must stay legal.** The checks require each stat to be 3-18 and at least 5 skills. The derived build has to pass `Checks.errors/1`, or `finalize/1` refuses.
3. **The GM sees almost nothing about the player today** (name and race). Without slice 3 the backstory is only decoration.
