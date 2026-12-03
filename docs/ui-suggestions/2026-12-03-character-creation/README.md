# Character creation: the idea and the fit

2026-12-03. Docs only. Slick's design for Case's plan, on top of the [Direction C build](../2026-12-02-direction-c-build/README.md) (slices 1-5 merged). Case's map of today's flow (main `e1d64d7`) is checked against my own reading of `lib/`. Updated after Fredrik's clarification: the player brings an idea, the GM fits it to the world, the player accepts or adjusts, then the sheet is sealed.

Fredrik wants creating a character to feel as elegant as the UI looks: opinionated, built to his taste. The idea may be short ("barbarian fighter") or deep (a rich character). Tweaks also make a famous idea the player's own; the design will not ship a copy of one. Personality is OCEAN only. There is one model, GameCharacter.

## In short

1. **One way in.** The player writes who they want to play. The only shortcut is "Quick start as Elara", on the home page.
2. **The GM fits the idea to the world** and annotates the page in red ink, then offers a fair copy. The player accepts or adjusts each tweak, and may redraft twice.
3. **The sheet is sealed.** OCEAN, d100 skills and stats fall out of the accepted text; the player may nudge the scales and swap two stats, once. One button: "Begin the tale".
4. **The player's words are kept.** The original idea, the accepted fair copy (as backstory) and the applied tweaks go in the character's `definition` map, with appearance and `portrait_url`. No migration.
5. **The portrait is the initials seal**, on the opening page and at the top of the character sheet panel. A generated portrait is opt-in and ships last. **The price of one image is not in the repo, so it is unknown.**
6. **It ships behind `UI_MANUSCRIPT`.** With the flag off, today's screen is untouched.

## Today's flow, from the code

Home (`HomeLive`) lists Tin Valley and Crossroads, each with "Create a character" (`/new/:adventure`, `CreateCharacterLive`) or "Quick start as Elara". The create screen uses the plain app layout, not the manuscript skin or its flag.

1. **Origin step:** pick a stat model (point buy, 4d6 dice with one re-roll, or "describe your character"), then a race (6), a class (7) and a past occupation (12).
2. **Stats step:** a 75-point buy (3-18) or the roll, plus race bonus picks.
3. **Skills step:** a 125-point budget on the d100 scale (steps of 5), at least 5 skills, up to 2 signature skills.
4. **Name step:** a typed name (required, 40 characters), a summary, "Begin adventure".
5. **Describe path:** replaces steps 2-3. The AI asks at most 2 questions and labels race, class, occupation and stats; the player approves. The prose is then thrown away.

**Required to start:** a name, legal stats and race picks, at least 5 skills within budget, and the approval on the describe path.

**What the GM uses later:** the prompt sees the name and race only (`Context.character_sheet/1`). Stats and skills feed the dice (CON sets the wound limit). OCEAN, Maslow and concerns are derived by `Defaults.derive/3` from race, occupation and a seed. I found nothing that puts the player's OCEAN or class into a prompt.

**Committee smells, confirmed:** four ways in; three skill scales (d100 in play, 1-7 in the screen copy, 5-25 in the describe prompt); a "Coming later" teaser while OCEAN is already derived; adventures listed twice; "Your first character is free" with no charge behind it; a point-buy draft is lost on reload.

## 1. The idea

One blank parchment page: "Here begins the tale of…". A free quill area takes one line or several paragraphs. The name line is optional; a name may come from the idea, or later from a gloss. Placeholders rotate, and are labelled as examples ("barbarian fighter"; "a smith's daughter who wants the Guild's ear").

If the idea is short (under about 25 words), the GM adds at most two marginal questions in the scribe's hand, for example "What did they lose?" and "What do they want?" Each takes a one-line answer, or the player picks "Leave it to the GM". A deep idea skips the questions and goes straight to the fit.

## 2. The fit

![The fit, 390 px (example, a deep idea)](fit-390.jpg)
![The fit, 1280 px (example, a deep idea)](fit-1280.jpg)

This is the key moment. The player's text stays on the page. The GM annotates it like a scribe's rubric: red-ink marginal glosses, tied to the words they touch, two to four numbered tweaks.

1. **World fit.** A short idea such as "barbarian fighter" gets: "No barbarians in Tin Valley. The closest are the chieftain's warband at the orc nest, up the cut." ("The cut", "the orc nest" and "the tin hills" are in the Tin Valley world files. If the world has no close match, use a labelled example, not an invented people.)
2. **Make it your own**, when the idea is a famous character: a new name, and one signature detail changed so it echoes without copying.
3. **The fair copy**, below: about 120 words in the manuscript voice, with a drop cap. It follows the accepted glosses.
4. **Each gloss** has a tiny "Accept" or "Keep mine" toggle. The fair copy updates to match.

A short idea gets more GM drafting in the fair copy, and fewer glosses. A deep idea gets more glosses, and less invented life. The mockups above are the deep idea. Both walkthroughs below are labelled examples, not game data.

**Example, a short idea.** The player writes "barbarian fighter". Two questions appear in the margin; the player picks "Leave it to the GM". The fit has one main gloss (no barbarians; the warband at the orc nest, up the cut) and a suggested name. The fair copy then does the rest: a life in the tin hills, a loss and a want the player did not have to invent.

**Example, a deep idea.** The player writes: "I want to play Logan Nine-fingers, called the Bloody Nine: a barbarian fighter who loses himself in a battle rage, and is missing a finger." Three glosses: a new name, Harr of the Cut; keep the nine fingers as the echo, drop "the Bloody Nine"; no barbarians in Tin Valley, the warband at the orc nest is the closest. The fair copy follows those accepts. (This famous character is used only to show the tweaks. The design will not ship a copy of one.)

Example fair copy, after those accepts:

> Down the goat track above the nest came Harr of the Cut, the dust of the warband still on his boots. A missing finger is a common enough wage in the tin hills, and a rage in a fight is something the valley has a quieter name for. The miners at the inn take him for another hard hand looking for Guild pay; they have not seen him lose himself. He keeps the ruined hand in a glove, and listens more than he speaks. What he wants from the cut, he keeps to himself. He will not go back up the ridge until the thing is done.

**Cost of the fit:** one prose AI call per draft, at most 3 per character (the first fit and two redrafts). There is no session yet, so only the day cap sees the call, like `character_text` today. It counts toward `AI_CAP_DAY_USD`. The describe path's calls go away. I did not measure the price of a fit.

Phone rules: one column; the glosses stack under the idea, still in rubric, with the same numbers as the marks in the text; tap targets at least 44 px; the button is full width at the bottom. The mockups use the merged tokens (`assets/css/manuscript.css`) and `c-common.css`.

## 3. Adjust

The player edits the fair copy inline, or writes one line back in the margin ("keep the fingers, change the name"). At most two redrafts. Each redraft is one more fit call, under the same cap of 3. After that the page can only be edited by hand.

## 4. Seal the page

![The sealed page, 390 px (example)](sealed-390.jpg)
![The sealed page, 1280 px (example)](sealed-1280.jpg)

The finished opening page: a drop cap, the name, the seal or portrait, and the accepted fair copy. OCEAN is derived from the text and shown as five prose scales, prefilled and open to a nudge. No numbers on the scales. "Leave it to fate" restores the derived values. Also on the page: the derived stats and the skills, on the d100 scale, and one light tweak: swap two stats, once. (A swap, not a re-roll: it is deterministic, keeps the total and the range, and there is no dice to cut back in.)

One button: "Begin the tale". The page becomes page one of the story. The seal also sits at the top of the character sheet panel, not in Present.

## 5. Portraits

1. **The seal is the default.** Free, instant, consistent. It is slice 5's `npc_initials/1` seal, now used for the player too.
2. **It has a home.** Opening page and the top of the character sheet panel. Both read `definition["portrait_url"]` and fall back to the seal, as slice 5 does for NPCs.
3. **"Commission a portrait" is opt-in:** one per character plus one redo, one house style (ink wash or woodcut on parchment), built from the fair copy and appearance. It counts against the day cap. At the cap the seal stays and the button says why.
4. **Ship order:** seal and the fit first. Measure the real cost of one portrait. Only then turn commissioning on behind its own flag.

**Cost facts, from the code:**
- `AI_CAP_DAY_USD` is read in `config/runtime.exs` as micro-USD. Unset means off. The day starts at midnight Stockholm time and counts every call, bots included (`AICalls.check_spend_caps/3`).
- `docs/hobby-mode.md` decides on `AI_CAP_DAY_USD=5` for prod. Setting it needs Fredrik's go. `docs/fly-secrets.md` and `hobby-mode.md` both say it is not set on prod today. I did not check live Fly secrets, so the cap may be off.
- Spend is one `ai_calls` row per call. A provider-billed cost wins when present; otherwise the `:llm_prices` table in `config/config.exs` is used. It holds four text models and **no image model**.
- There is no image-generation code in `lib/`. `portrait_url` exists only on NPCs, `nil` in the defaults, written by nothing. The old Supabase app used `grok-imagine-image` (`docs/character-creation-port.md`); no price is recorded there either.
- **Risk:** a call with an unknown price records a null cost, which sums as 0. A portrait call that returns no billed cost would never trip the cap. Commissioning must refuse to run unless it can record a cost, and must call `check_spend_caps` itself.

## 6. What to cut from today's flow

| Today | Verdict | Why |
| --- | --- | --- |
| Three stat models | Cut | One way in: the idea. |
| Point buy (75 points) and dice (4d6, re-roll) | Cut | Numbers are not a moment of the page. They fall out of the accepted fit; one swap tweaks them. |
| Race bonus picks | Move to GM-derived | `suggest` already picks them from the highest eligible stats. |
| Race, class and occupation as separate picks | Move to GM-derived | The accepted fit names them. Jev (or a small allowed-list classify) picks from the world's existing labels; Elixir then derives the numbers. The sheet still shows them. |
| A player pick of four origin cards | Cut | The GM's world-fit gloss replaces it. World files, not a menu, are the source. |
| Skills step (125 points, signature skills, suggest) | Move to GM-derived | `suggest_skills/1` gives a legal d100 build. The sheet shows it. |
| Describe path and its approval | Cut | The idea and the fit replace it. `character_text` calls stop. |
| "Coming later" line | Cut | Background and personality are now built. Standing stays fixed. |
| Step bar | Cut | Four moments on one page. |
| 1-7 and 5-25 skill copy | Cut | One scale: d100. |
| Second adventure list in `CreateCharacterLive` | Cut | One shared list. |
| "Your first character is free" | Cut | No charge exists behind it. |
| Quick start as Elara | Keep | The one shortcut, on the home page. |
| A typed name | Keep, optional at first | It may come from the idea or from a gloss. Still needed to begin. |
| OCEAN, derived by seed | Keep as the fallback | Now derived from the text first; "Leave it to fate" uses today's derive. |
| Standing, seniority | Keep fixed | Nothing asks them; no reason to start. |

## 7. Data: the character's `definition`

1. `idea`: the original text, and the answers to the two questions if any.
2. `backstory`: the accepted fair copy.
3. `tweaks`: the glosses and which the player accepted.
4. `appearance`: one optional line, empty unless the player writes it. Only a commissioned portrait reads it.
5. `portrait_url`: a URL, empty until a portrait is commissioned.

These are the keys an NPC definition already has (plus `idea` and `tweaks`). `finalize/1` writes them into the character map; session start copies that map into `world_state["character"]` and the row's `definition`, and `Pack.validate_player_character!/2` keeps extra keys. No migration and no new column. `ocean` is not new: the scales set the existing 0-10 value (`Levers.ocean_source/1`).

New `Draft` fields need an `upgrade/1` step for drafts already stored. The draft is saved from the first fit call, so a reload keeps the page.

## 8. Slices, smallest first

All sit behind `UI_MANUSCRIPT` (`UiManuscript.enabled?/1`), which the creation route must start to read. Commissioning gets its own flag. With the flag off, `/new/:adventure` is today's screen.

1. **The page frame and the idea.** The creation route renders in the manuscript layout with the quill area and the optional name. Then it hands over to today's steps, so this slice can ship alone. Also merges the two adventure lists.
2. **The fit, display first.** Glosses, toggles and a fair copy, driven by fixtures, so the page can be seen without an AI call.
3. **The fit, live.** One prose call per draft, at most 3, under the day cap. Short ideas get the two marginal questions first. This is the first slice that spends against the cap.
4. **Adjust.** Inline edit, one line in the margin, the two redrafts.
5. **Seal the page.** OCEAN scales, d100 stats and skills, the swap tweak, the seal on this page and at the top of the sheet, "Begin the tale". Race, class and occupation are classified from the accepted fit; Elixir derives the numbers.
6. **The GM prompt.** The accepted backstory (and the temperament sentence) go into a new `:session` section. This changes the cached prefix, so golden fixtures change in their own commit.
7. **Retire the old steps.** After Fredrik turns the flag on for everyone: remove the models, point buy, dice, describe path, and the "Coming later" and "free" copy. `PersonaCharacters` drives `CharacterCreation` too, so it moves first.
8. **Commission a portrait.** Last, flagged, and only after we measure one image.

## Where the code pushes back

1. **The fit call must not return the numbers.** `docs/call-types.md` says structured output from an LLM is a smell. The call writes the glosses and the fair copy, which the player reads. Race, class and occupation come from Jev (or a classify over the world's labels). Stats, skills and the first OCEAN pass come from Elixir (`suggest`, `Defaults.derive`). A later Jev read of the fair copy may nudge OCEAN; it must not emit a 3-18 stat block.
2. **Stats must stay legal.** Each stat must be 3-18 and there must be at least 5 skills, or `finalize/1` refuses (`Checks.errors/1`). A swap keeps the base values, so it stays legal. Check the final stats after race modifiers.
3. **The GM sees almost nothing about the player today.** Without slice 6 the backstory is decoration.
4. **The day cap may be off on prod.** A fit still has to call `check_spend_caps` and stop cleanly when the cap is hit, with the idea still on the page.
