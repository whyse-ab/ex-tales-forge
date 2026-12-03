# Character creation: the opening page

2026-12-03. Docs only. Slick's design for Case's plan, on top of the [Direction C build](../2026-12-02-direction-c-build/README.md) (slices 1-5 merged). Case's map of today's flow (main `e1d64d7`) is checked against my own reading of `lib/`.

Fredrik wants creating a character to feel as elegant as the UI looks: opinionated, built to his taste, not tuned for every user. He also wants backstories and portraits. Levers stay few: personality is OCEAN only, and there is one model, GameCharacter.

## In short

1. **One way in.** Creation is one manuscript page that fills with ink in four moments: Name, Origin, Temperament, Backstory. It ends on "Begin the tale". The only shortcut is "Quick start as Elara", which stays on the home page.
2. **Origin is the one choice that sets the numbers.** It names a race, a class and a past occupation together. Stats and skills fall out of it with today's Elixir. The player then gets one light tweak: swap two stats.
3. **The player's words are kept.** Backstory, the three answers behind it, appearance and the portrait go in the character's `definition` map. No migration.
4. **The portrait is the initials seal.** It shows on the opening page and at the top of the character sheet panel. A generated portrait is opt-in and ships last. **The price of one image is not in the repo, so it is unknown.**
5. **It ships behind `UI_MANUSCRIPT`**, the same flag as the skin. With it off, today's screen is untouched.

## Today's flow, from the code

Home (`HomeLive`) lists Tin Valley and Crossroads, each with "Create a character" (`/new/:adventure`, `CreateCharacterLive`) or "Quick start as Elara". The create screen uses the plain app layout, not the manuscript skin or its flag.

1. **Origin step:** pick one of three stat models (point buy, 4d6 dice with one re-roll, "describe your character"), then a race (6), a class (7, "none" included) and a past occupation (12 choices).
2. **Stats step:** a 75-point buy over six stats (3-18), or the roll, plus race bonus picks.
3. **Skills step:** a 125-point budget on the d100 scale (steps of 5), at least 5 skills, up to 2 signature skills, a "suggest" button.
4. **Name step:** a typed name (required, 40 characters), a summary, "Begin adventure".
5. **Describe path:** replaces steps 2-3. The AI asks at most 2 questions and labels race, class, occupation and stats; the player approves. One or two `character_text` calls.

**Required to start:** a name, legal stats and race picks, at least 5 skills within budget, and the approval on the describe path.

**What the GM uses later:**
- The GM prompt sees the name and race only (`Context.character_sheet/1`, a `:session` section in the cached prefix). The player's description is thrown away; the describe path keeps labels, not prose.
- Stats and skills feed the dice rules (CON sets the wound limit). Kit and coins feed inventory and trade.
- OCEAN, Maslow and concerns are derived at the end by `Defaults.derive/3` from race, occupation and a seed. I found nothing that puts the player's OCEAN or class into a prompt. NPC reactions do read NPC OCEAN.

**Committee smells, confirmed in code:**
- Four ways in: point buy, dice, describe, Elara.
- Three skill scales: d100 in play and `creation.json`, 1-7 in the screen copy and `CharacterCreation`'s docs, 5-25 in the describe prompt.
- A "Coming later: Background, Standing, Origin, Personality & concerns, AI assist" line, while OCEAN is already derived and "AI assist" is already a model.
- Adventures are listed twice (`HomeLive` and `CreateCharacterLive`).
- "Your first character is free" has no charge behind it.
- A point-buy draft is lost on reload; a roll or an AI draft is kept.

## 1. The opening page: four moments

![Temperament moment, 390 px (example)](temperament-390.jpg)
![Temperament moment, 1280 px (example)](temperament-1280.jpg)

One parchment page. Each moment writes onto it and stays. The four small-caps words at the top are a folio, not a wizard.

1. **Name.** "Here begins the tale of ____." One quill line. "Suggest a name" is optional and draws from the world's naming lists. A name is the only thing the page truly needs.
2. **Origin.** At most 4 small illuminated choices with one line of lore each, authored per world. Each one names a race, a class and a past occupation. **Decision: class and occupation fold into Origin as one choice; they are not GM-derived.** The GM would need an LLM or Jev call to return them, and `docs/call-types.md` calls structured LLM output a smell. An authored choice is free, exact, and gives each origin a line of lore.
3. **Temperament.** Five paired prose scales, centred by default (guarded to trusting, careless to careful). A live sentence rewrites as you move them: "She trusts slowly and plans everything." No numbers. The scales set `ocean`, which is derived today and stays the fallback. "Leave it to fate" keeps today's derived values.
4. **Backstory.** Section 2.

![The finished opening page, 390 px (example)](opening-390.jpg)
![The finished opening page, 1280 px (example)](opening-1280.jpg)

The page ends with a drop cap, the name, the seal or portrait, and the backstory. One button: "Begin the tale". It becomes page one of the story.

**The light tweak, decision: swap two stats.** On the finished page a quiet "Adjust" link opens the six derived stats; the player picks two and swaps them. Once. Why a swap and not a re-roll: it is deterministic, keeps the total and the range, and there is no dice to cut back in. Skills stay as derived and show on the d100 scale, like play.

Phone rules: one column, each scale stacks with its track under the two words, tap targets at least 44 px, the button is full width at the bottom. The mockups use the merged tokens (`assets/css/manuscript.css`) and `c-common.css`. Every name and sentence in them is an example.

## 2. Backstory, both ways

1. **Default: three one-line prompts.** "Where were you raised?", "What did you lose?", "What do you want?"
2. **The GM drafts about 120 words** in the manuscript voice from the answers, the origin and the temperament sentence. It is a prose call, which `docs/call-types.md` allows. It returns no stats or other structured fields.
3. **The player edits inline, or presses "Redraft"** (at most 2). A link, "Write it myself", opens a blank page and skips the prompts.
4. **Kept and used.** The text and the three answers go in `definition`. A new section in the GM prompt carries the backstory and the temperament sentence (slice 3).
5. **Appearance** is one optional line under the seal ("How do they look?"). It is empty unless the player writes it. Only a commissioned portrait reads it.

Example paragraph (an example, not game data), for Maren Voss, valley-born, answers "the smelters of the high valley / my brother / who signed the order":

> Maren Voss was raised among the smelters of the high valley, where every child learned to read a furnace before a book. She trusts slowly and plans everything; it is how the village taught her to keep what little it had. Three winters ago the lower shaft took her brother, and with him the only voice that ever made her laugh at herself. Men who did not look her in the eye sealed the shaft. She keeps the lamp he left her, unlit, and one purpose beside it: to learn who signed the order, and what they were so careful to bury.

Cost of one draft: one prose call with no session, so only the day cap sees it (like `character_text` today). The describe path's calls go away. I did not measure the price of a draft.

## 3. Portraits

1. **The seal is the default.** Free, instant, consistent. It is slice 5's `npc_initials/1` seal.
2. **It has a home for the player.** The seal (or portrait) sits on the opening page and at the top of the character sheet panel (slice 4), not in Present. Both read `definition["portrait_url"]` and fall back to the seal, as slice 5 does for NPCs.
3. **"Commission a portrait" is opt-in:** one per character plus one redo, one house style (ink wash or woodcut on parchment), built from origin, backstory and appearance. It counts against the day cap. At the cap the seal stays and the button says why.
4. **Ship order:** seal and backstory first. Measure the real cost of one portrait. Only then turn commissioning on behind its own flag.

**Cost facts, from the code:**
- `AI_CAP_DAY_USD` is read in `config/runtime.exs` as micro-USD. Unset means off. The day starts at midnight Stockholm time and counts every call, bots included (`AICalls.check_spend_caps/3`).
- `docs/hobby-mode.md` decides on `AI_CAP_DAY_USD=5` for prod. Setting it needs Fredrik's go. `docs/fly-secrets.md` and `hobby-mode.md` both say it is not set on prod today. I did not check live Fly secrets, so the cap may be off.
- Spend is one `ai_calls` row per call. A provider-billed cost wins when present; otherwise the `:llm_prices` table in `config/config.exs` is used. It holds four text models and **no image model**.
- There is no image-generation code in `lib/`. `portrait_url` exists only on NPCs, `nil` in the defaults, written by nothing. The old Supabase app used `grok-imagine-image` (`docs/character-creation-port.md`); no price is recorded there either.
- **Risk:** a call with an unknown price records a null cost, which sums as 0. A portrait call that returns no billed cost would never trip the cap. Commissioning must refuse to run unless it can record a cost, and must call `check_spend_caps` itself.

## 4. What to cut from today's flow

| Today | Verdict | Why |
| --- | --- | --- |
| Three stat models | Cut | One way in. |
| Point buy (75 points) and dice (4d6, re-roll) | Cut | Numbers are not a moment of the page. Origin sets them; one swap tweaks them. |
| Race bonus picks | Move to GM-derived | `suggest` already picks them from the highest eligible stats. |
| Race (6, global) | Move into Origin | An origin names its race. |
| Class (7) and past occupation (12) | Move into Origin | Chosen once, by the origin. They still show on the sheet. |
| Skills step (125 points, signature skills, suggest) | Move to GM-derived | `suggest_skills/1` gives a legal d100 build. The sheet shows it. |
| Describe path and its approval | Cut | The backstory prompts replace it. `character_text` calls stop. |
| "Coming later" line | Cut | Origin, background and personality are now built. Standing stays fixed. |
| Step bar | Cut | Four moments on one page. |
| 1-7 and 5-25 skill copy | Cut | One scale: d100. |
| Second adventure list in `CreateCharacterLive` | Cut | One shared list; `HomeLive` and the screen both read it. |
| "Your first character is free" | Cut | No charge exists behind it. |
| Quick start as Elara | Keep | The one shortcut, on the home page. |
| Name | Keep | The only required answer. |
| OCEAN, derived by seed | Keep as the default | "Leave it to fate". |
| Standing, seniority | Keep fixed | Nothing asks them; no reason to start. |

## 5. Data: the character's `definition`

1. `backstory`: text.
2. `backstory_prompts`: the three answers.
3. `appearance`: one optional line.
4. `portrait_url`: a URL, empty until a portrait is commissioned.

These are the keys an NPC definition already has. `finalize/1` writes them into the character map; session start copies that map into `world_state["character"]` and the row's `definition`, and `Pack.validate_player_character!/2` keeps extra keys. No migration and no new column. `ocean` is not new: the scales set the existing 0-10 value in the same map (`Levers.ocean_source/1`). Origins are world content (up to 4 entries per world, each naming an existing race, class and occupation plus one lore line) in the pack's `character_defaults.json`.

New `Draft` fields (`origin`, `ocean`, the backstory keys) need an `upgrade/1` step for drafts already stored. The draft is saved from the Name moment on, so a reload keeps the page.

## 6. Slices, smallest first

All sit behind `UI_MANUSCRIPT` (`UiManuscript.enabled?/1`), which the creation route must start to read. Commissioning gets its own flag. With the flag off, `/new/:adventure` is today's screen.

1. **The page frame.** The creation route renders in the manuscript layout with the Name moment, then hands over to today's steps. Display only. Also merges the two adventure lists.
2. **Temperament.** The five scales and the live sentence. Writes `ocean`. "Leave it to fate" calls today's derive.
3. **Backstory, written by hand.** The keys in `definition` and the GM prompt section. This changes the cached prefix, so golden fixtures change in their own commit.
4. **Origin.** Pack content and the four choices. Race, class, occupation, stats and skills now come from it, with the swap tweak.
5. **GM-drafted backstory.** The prose call, Redraft, and the cap behaviour.
6. **The finished page.** Drop cap, seal, "Begin the tale", and the seal at the top of the sheet panel.
7. **Retire the old steps.** After Fredrik turns the flag on for everyone: remove the models, point buy, dice, describe path, and the "Coming later" and "free" copy. `PersonaCharacters` drives `CharacterCreation` too, so it moves first.
8. **Commission a portrait.** Last, flagged, and only after we measure one image.

## Where the code pushes back

1. **"Numbers fall out of origin, OCEAN and backstory" is true only for origin in this version.** Stats and skills are structured data. Taking them from OCEAN or free text means an LLM or Jev call, which `docs/call-types.md` discourages. A later Jev read of the backstory could nudge them. Until then OCEAN and backstory change the GM's voice, not the dice.
2. **Stats must stay legal.** Each stat must be 3-18 and there must be at least 5 skills, or `finalize/1` refuses (`Checks.errors/1`). A swap keeps the base values, so it stays legal. Check the final stats after race modifiers.
3. **The GM sees almost nothing about the player today.** Without slice 3 the backstory is decoration.
