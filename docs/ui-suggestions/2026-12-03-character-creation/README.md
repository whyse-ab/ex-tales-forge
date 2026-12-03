# Character creation: the first conversation

2026-12-03. Docs only. Slick's design for Case's plan, on top of the [Direction C build](../2026-12-02-direction-c-build/README.md) (slices 1-5 merged). Case's map of today's flow (main `e1d64d7`) is checked against my own reading of `lib/`. This replaces the four-moments design in [PR #699](https://github.com/whyse-ab/ex-tales-forge/pull/699) (already merged).

Fredrik wants creating a character to feel as elegant as the UI looks, and to be an honest conversation in the GM's own voice, not a form with a review step. The player brings an idea, short or deep. The GM can refuse it and offer an in-world alternative, and the two go back and forth until they agree. Personality is OCEAN only. There is one model, GameCharacter.

There are no glosses, no toggles, and no four moments.

## In short

1. **One way in.** Creation is the first conversation of the tale, in the same story-column styling as play. The only shortcut is "Quick start as Elara", on the home page.
2. **The GM speaks in manuscript prose.** Each turn, it either accepts, asks at most one question, or refuses and offers one concrete alternative. It never refuses without offering something.
3. **A "character so far" slip** stays pinned and updates after every GM turn. No toggles.
4. **When they agree**, the GM offers to write it down. The seal moment follows, and the conversation is kept as a folded prologue above page one.
5. **The player's words are kept.** The transcript, the agreed paragraph (as backstory) and the slip fields go in the character's `definition` map. No migration.
6. **The portrait is the initials seal**, on the sealed page and at the top of the character sheet panel. A generated portrait is opt-in and ships last. **The price of one image is not in the repo, so it is unknown.**
7. **It ships behind `UI_MANUSCRIPT`.** With the flag off, today's screen is untouched.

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

## 1. The first conversation

![A refusal, 390 px (example)](conversation-390.jpg)
![A refusal, 1280 px (example)](conversation-1280.jpg)

It reads like the first scene of play and uses the same story-column styling. The GM speaks in manuscript prose, with a drop cap on its first reply. The player's lines are italic entries, the same as player actions in play, typed on the same quill line ("Write").

1. The GM opens, with a fixed line and no AI call: "Here begins a tale. Who will you be?"
2. The player answers in a line or in paragraphs.
3. Each GM turn, honestly and in character, does one of three things: **accepts**, **asks at most one question**, or **refuses and offers an alternative**. A refusal names the reason in one plain line (it doesn't fit this world, or it copies a famous character too closely), then offers one concrete in-world alternative, built from real places and peoples in the world files. The GM never refuses without offering something, and never invents a people or a curse the files do not have.
4. A small **"character so far" slip** stays pinned: at the top of the sheet panel on a laptop, and as a collapsed strip above the input on a phone. It shows the name, the origin, one line of who they are, and the seal. It updates after every GM turn. No toggles. Until a name is agreed, the seal shows a mark and the name reads "Not yet named".

Phone rules: one column; the conversation scrolls; the slip is a compact strip above the quill; tap targets at least 44 px. The mockups use the merged tokens (`assets/css/manuscript.css`) and `c-common.css`. Every name and line in them is an example.

**Cost:** each GM turn is one prose AI call, against the day cap, with a hard limit of about 8 GM turns per character. The opening line is free. The describe path's `character_text` calls go away. I did not measure the price of a turn.

## 2. Three walks, all labelled examples

**A short idea.** The player writes "barbarian fighter". The GM refuses the word, because there are no barbarians in Tin Valley, and offers a hard hand who came down the cut from the chieftain's warband at the orc nest (both are in the world files). The player agrees, or asks to change a detail. The GM may then ask one question, for example "What did they lose?" A short idea needs more of the GM's drafting, but still only one question at a time.

**A deep borrowed idea.** The player writes: "I want to play Logan Nine-fingers, called the Bloody Nine: a barbarian fighter who loses himself in a battle rage, and is missing a finger." The GM refuses the copy: it is too close to a famous character, and there are no barbarians here. It offers a new name, keeps the nine fingers as the echo, drops "the Bloody Nine", and fits the fighter to the cut and the warband. The player may answer in the same voice ("keep the fingers, change the name"). They go back and forth until they agree. The design will not ship a copy of a famous character.

**A refusal.** The player writes: "I want to play Wolverine. The claws, the healing, the works." The GM answers, in the mockups above: "I'm sorry, I can't allow Marvel's Wolverine in this game. He copies a famous character too closely, and he doesn't belong in Tin Valley. How about a human warrior who came out of the old adit off the west road, where the miners cut a warning into the rock: a shape like an open hand?" The old adit, the west road and the open-hand carving are in the Tin Valley world files (`priv/adventures/tin_valley/extensions/inn_world/world/old_adit.md`). There is no written curse in those files, so the offer does not invent one. The slip updates to the offer: not yet named; origin, the old adit off the west road; "A human warrior, marked by the open hand."

## 3. Agreement and the seal

When the player agrees, or after about six exchanges, the GM offers: "Then it is settled. Shall I write it down?" If the player says yes, the seal moment follows.

![The sealed page, 390 px (example)](sealed-390.jpg)
![The sealed page, 1280 px (example)](sealed-1280.jpg)

The conversation is kept as a prologue, folded above page one. The page itself holds a drop cap, the name, the seal or portrait, and a paragraph of about 120 words in the manuscript voice (the agreed tale). OCEAN is derived from that text and shown as five prose scales, prefilled and open to a nudge. No numbers on the scales. Also on the page: the derived stats and the skills, on the d100 scale, and one light tweak: swap two stats, once. (A swap, not a re-roll: it is deterministic, keeps the total and the range, and there is no dice to cut back in.)

One button: "Begin the tale". The page becomes page one of the story. The seal also sits at the top of the character sheet panel, not in Present.

Example paragraph (an example, not game data), after the Wolverine refusal was accepted as the adit offer, and named Senn of the Adit:

> Off the west road came Senn of the Adit with pine needles in his cloak and a scar across the palm, the same shape the old miners cut into the rock above the mouth: an open hand. He does not speak of what he saw under the rotten timbers. The village takes him for another hard hand the Guild might hire as steel; they have not seen him close that hand in a fight. He drinks at the Valley Inn, pays Brenna in copper, and looks east toward the cut only when he thinks no one is watching. What he wants from the hill, he has not said.

## 4. Portraits

1. **The seal is the default.** Free, instant, consistent. It is slice 5's `npc_initials/1` seal, now used for the player too.
2. **It has a home.** The sealed page, and the top of the character sheet panel. Both read `definition["portrait_url"]` and fall back to the seal, as slice 5 does for NPCs. During the conversation the slip shows the same seal, or a mark if there is no name yet.
3. **"Commission a portrait" is opt-in:** one per character plus one redo, one house style (ink wash or woodcut on parchment), built from the agreed paragraph and appearance. It counts against the day cap. At the cap the seal stays and the button says why.
4. **Ship order:** the conversation and the seal first. Measure the real cost of one portrait. Only then turn commissioning on behind its own flag.

**Cost facts, from the code:**
- `AI_CAP_DAY_USD` is read in `config/runtime.exs` as micro-USD. Unset means off. The day starts at midnight Stockholm time and counts every call, bots included (`AICalls.check_spend_caps/3`).
- `docs/hobby-mode.md` decides on `AI_CAP_DAY_USD=5` for prod. Setting it needs Fredrik's go. `docs/fly-secrets.md` and `hobby-mode.md` both say it is not set on prod today. I did not check live Fly secrets, so the cap may be off.
- Spend is one `ai_calls` row per call. A provider-billed cost wins when present; otherwise the `:llm_prices` table in `config/config.exs` is used. It holds four text models and **no image model**.
- There is no image-generation code in `lib/`. `portrait_url` exists only on NPCs, `nil` in the defaults, written by nothing. The old Supabase app used `grok-imagine-image` (`docs/character-creation-port.md`); no price is recorded there either.
- **Risk:** a call with an unknown price records a null cost, which sums as 0. A portrait call that returns no billed cost would never trip the cap. Commissioning must refuse to run unless it can record a cost, and must call `check_spend_caps` itself.

## 5. What to cut from today's flow

| Today | Verdict | Why |
| --- | --- | --- |
| Three stat models | Cut | One way in: the conversation. |
| Point buy (75 points) and dice (4d6, re-roll) | Cut | Numbers are not a moment of the page. They fall out of the agreed tale; one swap tweaks them. |
| Race, class, occupation and race bonus picks | Move to GM-derived | The agreed slip names them. Jev (or a small allowed-list classify) picks from the world's existing labels; Elixir then derives the numbers. |
| Skills step (125 points, signature skills, suggest) | Move to GM-derived | `suggest_skills/1` gives a legal d100 build. The sheet shows it. |
| Describe path and its approval | Cut | The conversation replaces it. `character_text` calls stop. |
| "Coming later" line, step bar, 1-7 and 5-25 skill copy | Cut | One conversation, one scale: d100. |
| Second adventure list in `CreateCharacterLive` | Cut | One shared list. |
| "Your first character is free" | Cut | No charge exists behind it. |
| A form, glosses, toggles, or a fair-copy review | Cut | The GM speaks in its own voice. The player answers in theirs. |
| Four moments (Name, Origin, Temperament, Backstory) | Cut | Withdrawn. The conversation is the flow. |
| A player pick of four origin cards | Cut | The GM's in-world alternative replaces it. World files, not a menu, are the source. |
| Quick start as Elara | Keep | The one shortcut, on the home page. |
| A name | Keep, agreed in talk | Needed to begin. Until then the slip says "Not yet named". |
| OCEAN, derived by seed | Keep as the fallback | Now derived from the agreed text first; "Leave it to fate" uses today's derive. |
| Standing, seniority | Keep fixed | Nothing asks them; no reason to start. |

## 6. Data: the character's `definition`

1. `transcript`: the conversation, GM and player lines in order.
2. `backstory`: the agreed paragraph.
3. `slip`: the name, the origin, and the one line of who they are, as last shown.
4. `appearance`: one optional line, empty unless the player writes it. Only a commissioned portrait reads it.
5. `portrait_url`: a URL, empty until a portrait is commissioned.

`finalize/1` writes them into the character map; session start copies that map into `world_state["character"]` and the row's `definition`, and `Pack.validate_player_character!/2` keeps extra keys. No migration and no new column. `ocean` is not new: the scales set the existing 0-10 value (`Levers.ocean_source/1`).

The draft is saved from the first player line, so a reload keeps the conversation. Old drafts need an `upgrade/1` step.

## 7. Slices, smallest first

All sit behind `UI_MANUSCRIPT` (`UiManuscript.enabled?/1`), which the creation route must start to read. Commissioning gets its own flag. With the flag off, `/new/:adventure` is today's screen.

1. **The conversation, display first.** The creation route uses the play layout: story column, quill, slip (sheet on a laptop, strip above the input on a phone). The opening line is the fixed sentence. Fixture lines can ship this slice alone, with no AI call. Also merges the two adventure lists.
2. **The conversation, live.** Each GM turn is one prose call, under the day cap, with a hard limit of about 8. The model may only accept, ask one question, or refuse with one alternative taken from the world files. The slip updates after every turn. This is the first slice that spends against the cap.
3. **The seal.** After agreement, the paragraph, the d100 stats and skills, the swap tweak, the OCEAN scales, the seal on this page and at the top of the sheet, "Begin the tale", and the conversation folded above as a prologue. Race, class and occupation are classified from the agreed slip; Elixir derives the numbers.
4. **The GM prompt.** The agreed backstory (and the temperament sentence) go into a new `:session` section. This changes the cached prefix, so golden fixtures change in their own commit.
5. **Retire the old steps.** After Fredrik turns the flag on for everyone: remove the models, point buy, dice, describe path, and the "Coming later" and "free" copy. `PersonaCharacters` drives `CharacterCreation` too, so it moves first.
6. **Commission a portrait.** Last, flagged, and only after we measure one image.

## Where the code pushes back

1. **The GM turn must not return the numbers.** `docs/call-types.md` says structured output from an LLM is a smell. The call writes the next prose line, which the player reads. Race, class and occupation come from Jev (or a classify over the world's labels) after agreement. Stats, skills and the first OCEAN pass come from Elixir (`suggest`, `Defaults.derive`).
2. **A refusal must not invent the world.** Alternatives have to name places and peoples that exist in the adventure's files. If the files have no close match, the offer should say so and stay with what is there (as the old adit's open hand does). There is no curse written in the Tin Valley files, so the Wolverine offer does not invent one.
3. **Stats must stay legal.** Each stat must be 3-18 and there must be at least 5 skills, or `finalize/1` refuses (`Checks.errors/1`). A swap keeps the base values, so it stays legal.
4. **The GM sees almost nothing about the player today.** Without slice 4 the backstory is decoration.
5. **The day cap may be off on prod.** Every GM turn still has to call `check_spend_caps` and stop cleanly when the cap or the 8-turn limit is hit, with the conversation still on the page.
