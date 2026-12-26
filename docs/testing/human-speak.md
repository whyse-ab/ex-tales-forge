# Human-speak playtest library

A curated, anonymized library of real human player phrasing for playtesting Tales Forge. It complements [the MUD-speak tester brief](jev-mud-speak.md) with the casual grammar, shortcuts, and tabletop habits that human players use in live games.

## How to use this library

- **Pick 1–2 styles per run.** Before a playtest run, playtesters (including Gentry) choose one or two patterns below and stay in that voice across the scene.
- **Invent fresh variations.** Treat the examples as grammar and habit templates, not a script. Change the items, coins, characters, places, and phrasing on every run instead of replaying verbatim lines.
- **Keep additions compact and anonymous.** When a new live human playtest surfaces a recurring habit, add a short anonymized pattern or 2–3 example lines here. Never store player handles, account ids, or raw turn logs in the repository.
- **Graduate misses to the eval set.** When a pattern breaks intent parsing or turn handling, report the miss on issue [#975](https://github.com/whyse-ab/ex-tales-forge/issues/975) and graduate the failing line into `test/fixtures/intent_eval/mud_speak/items.jsonl`.

## Seeded patterns (live playtest, 2026-12-25)

### 1. Bare bargaining and deal-closing fragments

Players often answer an offer or counter a price with a bare number or a single word instead of a full sentence.

- **Examples:** `"30 gold"`, `"Three gold it is then"`, `"Deal"`, `"We accept your pay and terms"`
- **Fresh variations:** Counter with a bare coin amount (`"12 silver"`, `"make it five"`), accept with one word (`"Done"`, `"Sold"`, `"Agreed"`), or close terms in a short fragment.
- **Watch for:** An open offer should settle or counter cleanly with no slash command or full sentence.

### 2. Casual grammar, typos, and impatient departures

Players drop apostrophes, type lowercase `i`, and leave a place in a run-on line without naming a route.

- **Examples:** `"Im leaving!"`, `"i leave the tavern and go on my own adventure"`, `"Finish up everyone, let's go"`
- **Fresh variations:** Drop punctuation and capitals (`"im out"`, `"lets head out"`, `"i walk out of here"`), mix a quick typo into a departure, or tell the group to move on without naming the destination place.
- **Watch for:** Leaving in plain words should resolve to the way out rather than stalling or asking for a route name.

### 3. Tabletop out-of-character (OOC) requests

Tabletop players sometimes speak directly to the engine to ask for mechanics, skill checks, or rerolls.

- **Examples:** `"Roll again."`, `"Reroll for Persuasion"`
- **Fresh variations:** Ask for a named check (`"Can I roll Perception?"`, `"Try Persuasion again"`), ask to retry a failed move, or state a tabletop mechanic directly.
- **Watch for:** The turn engine should handle OOC mechanic requests cleanly without breaking character narration or throwing an error.

### 4. Descriptive targeting instead of exact names

Players refer to a character, stranger, or place by appearance, role, or age inside a command or speech line rather than using the exact name.

- **Examples:** `"/go to the older lady in her sixties"`
- **Fresh variations:** Combine a slash command or plain speech with a visual detail (`"/go to the tall smith by the hearth"`, `"ask the young clerk by the counter"`, `"walk over to the grey-haired merchant"`).
- **Watch for:** Descriptive targets should match the visible character or place in the scene when one clearly fits.

### 5. Companion delegation and physical staging

Players direct a companion to act, position characters next to one another in the scene, or address a companion who is not in the current place.

- **Examples:** `"Ness, go speak to her."`, `"I bring forward Ness to Marit"`
- **Fresh variations:** Tell a companion to talk, wait, or inspect something (`"Hilde, ask him about the bridge"`), stage two characters together (`"I step aside and wave Tomas over to the table"`), or call out to a companion who stayed behind in another place.
- **Watch for:** Commands and speech aimed at a companion should distinguish present companions from absent ones and keep unrelated trade and movement commands separate.

### 6. Roleplay banter and idiomatic speech

Players write playful lines that contain trade-adjacent words without meaning to buy, sell, or give an item.

- **Examples:** `"I'll work the tap, thank you!"`
- **Fresh variations:** Use idiomatic or joking lines near a merchant or innkeep (`"Put it on my tab, ha"`, `"I'll buy that story when pigs fly"`, `"Take a load off"`, `"Give me a break"`).
- **Watch for:** Banter with trade-adjacent verbs should stay speech or narration and should leave offers closed and keep coins and items untouched.
