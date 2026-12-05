# Character creation v2: the page that writes itself

2026-12-03. Docs only. Slick's ground-up player flow, after Fredrik's verdict on creation as it is live on prod tonight: "this is horrible. we need to improve this flow a lot! let's rethink this from the ground up." This replaces the conversation-first design in [2026-12-03-character-creation](../2026-12-03-character-creation/README.md). The narrator prologue from that doc stays as it is.

**Update 2026-12-05:** the page now differs from this note in three ways. The "✒ your words" and "✒ your change" marks are gone: only a value the GM set has a mark, a quiet "GM's suggestion". The text parts are edited in place, with a pencil, Enter or a blur to save and a cross to cancel, and there is no Save or Cancel row. The stats and the personality scales are sliders with "points left" for the six stats. See [the sheet proposal](../2026-12-05-chargen-sliders/proposal.md), the [decision](../../decisions.md) and the [tech note](../../character-creation-v2-tech-note.md). The text below is the design as agreed on 3 Dec 2026.

Fredrik chose Direction A on 3 Dec 2026 (20:47, Europe/Stockholm). His other decisions are in [Decisions](#decisions-fredrik-2026-12-03).

It covers the player flow only. The technical diagnosis is being done separately. Where a direction needs something from the system, it is listed under [What the system has to guarantee](#what-the-system-has-to-guarantee).

All character text, names, numbers and GM lines below are **example text**, written for this doc. None of it is player data or a measurement.

## In short

1. **The character page is the main surface, and the talk sits in the margin.** Today the chat is the product and the slip is a passive mirror, which stays empty until the GM decides something. Flip it. The player watches the character get written, part by part, from their first line.
2. **The player's words land on the page on the same turn,** marked "✒ your words". The GM can't overwrite them. Only the player can.
3. **The GM fills every part the player hasn't:** name, people, calling, past, the six stats, temperament, look and story. Each one is marked "❧ GM's suggestion" and can be changed in place or by asking.
4. **Canon options come as suggestions,** drawn from the adventure's canon list (`priv/adventures/<adventure>/canon.json`) and its places and people.
5. **Only "Begin the tale" ends it.** It is always visible. There is no turn cap and the GM never offers to settle. Anything still blank is filled in and shown before the seal.

**Chosen: Direction A, the page that writes itself** (Fredrik, 2026-12-03).

## What went wrong, as the player saw it

From Case's description of tonight's prod screenshot. The player wrote "surly dwarven ex-smith, warhammer warrior, passion for cooking", then "I think he should be an ex-miner".

1. **Their input was ignored.** "Ex-miner" was a plain answer, and the GM didn't take it. Five ideas in the first line (dwarf, warrior, warhammer, smith, cooking) came back as one question.
2. **The options repeated.** The same Miner or Soldier pair came back three times. Neither was something the player asked for, and the second refusal of it changed nothing.
3. **There was no visible progress.** The slip read "Origin not chosen" and every scale showed "—" after three exchanges. The player had no evidence they were being heard, and no idea how close they were to playing.
4. **The player wasn't in charge.** The only way forward was to get the GM to agree. The player couldn't simply set the thing they wanted.

Every direction below is judged on whether it makes these four impossible by design, not just less likely.

## What the player brings

Players arrive anywhere on this range. The flow has to work for all of it without asking which kind they are.

1. **Nothing.** "I don't know, surprise me." The GM writes a whole character, the player reads it, then changes or begins.
2. **A one-line idea.** "Surly dwarven ex-smith, warhammer warrior, passion for cooking." The page fills from it in one turn. The GM fills the gaps and asks one thing.
3. **A few hard choices.** "Elf, ranger, high DEX." Those three are locked as theirs and everything else is suggested.
4. **A deep concept.** Several paragraphs of backstory. Every part it settles goes on the page as their words. The GM only fills what's missing, and it says plainly where the concept steps outside the canon (see the smith below).

## Direction A: the page that writes itself (chosen)

![Direction A after the first line, 1280 px (example)](a-turn1-1280.jpg)
![Direction A after "I think he should be an ex-miner", 1280 px (example)](a-turn2-1280.jpg)
![Direction A, 390 px (example)](a-turn2-390.jpg)

[Phone, after turn 1](a-turn1-390.jpg).

One parchment page with eight parts in a fixed order: **Name, People, Calling, Past, The sheet, How they carry themselves, Look, Story.** The talk with the GM sits in the right margin on a laptop, and below the page on a phone. On a phone, the latest GM line and the quill stay pinned at the bottom, and "Begin the tale" sits under the quill.

1. **What the player sees build up.** Every part is filled from the first turn, so nothing reads "not chosen". Each part says whose it is: "✒ your words" with the player's quote, or "❧ GM's suggestion". When a turn changes a part, it gets a gold wash, and the old value is struck through beside the new one ("Miner ~~Laborer~~").
2. **Three ways to change anything, all equal.** Say it in the margin ("make him an ex-miner"). Tap a suggestion chip under a part. Or edit the part in place. Stats use ‹ › to move one point. The temperament scales drag or tap.
3. **Stats show live with their reasons.** Under each number is its source ("warrior", "+1 miner", "surly"), so a change has a visible cause.
4. **Personality is five word scales,** using the poles already on the slip: set in their ways ↔ curious, careless ↔ careful, private ↔ outgoing, guarded ↔ trusting, unshaken ↔ easily rattled. A line says which marks came from the player's words ("Guarded and private from your 'surly'") and which are the GM's first guess.
5. **Canon suggestions are chips, never forced pairs.** Names come from the world's naming pools. Story hooks come from the adventure's places and people (the Valley Inn, Brask's forge, the old adit). A part the player set themselves gets no alternative chips, only "change".
6. **When they feel done.** "Begin the tale" is always there, with one line under it: "Only this ends it. Anything still blank, the GM fills in and shows you first." A player who wants more can keep talking for as long as they like. The seal and the opening paragraph from the earlier design follow.

**Tradeoffs.**

- For: all four failures are impossible by layout, because the page is the state and the player can always set it directly. It serves both the fast player (one line, Begin) and the deep one. It is the same shape as the character sheet in play, so creation teaches the sheet.
- Against: a full page on turn one is a lot to read on a phone. That is why parts stay one or two lines, with story and look short. It also needs the system to update the parts every turn (see below), which is more than one prose reply.

## Direction B: the talk fills the slip live

![Direction B after turn 2, 1280 px (example)](b-turn2-1280.jpg)

[Phone](b-turn2-390.jpg).

This keeps today's shape, with the conversation as the main column and the slip at the side. It adds a "Written down:" note under every player line, and the slip fills on the same turn.

- For: the smallest change from what's live. It is the most immersive for players who want to stay in voice.
- Against: the conversation is still the only way to change anything, so a GM that misunderstands still traps the player. Failure 4 stays possible. The slip is too narrow to show reasons, stats tweaks and canon chips without becoming a second page. In practice it turns into A, squeezed.

## Direction C: pick, then flavour

![Direction C, 1280 px (example)](c-cards-1280.jpg)

[Phone](c-cards-390.jpg).

Rows of canon cards (6 peoples, 7 callings, 12 pasts) come first. The player picks, then writes their own touch, and the GM flavours it into a line.

- For: the fastest path, and clear canon. It can never misread a pick.
- Against: it is a form, and "the GM helps with every part" becomes "the GM decorates at the end". It is worst for a one-line idea: "ex-smith" has no card, so the player is pushed to the nearest one, which is the same feeling as tonight's Miner/Soldier pair. Paul, the role-player, is put off by exactly this.

## Why A

Fredrik chose A.

1. **It is the only direction where the player can always set any part directly.** That is what makes "ignored" and "repeated" impossible, not just rarer.
2. **Progress is the page itself.** Nothing on it is ever empty, and every change shows.
3. **It meets all of Fredrik's standing wants without a mode switch.** The GM helps with every part, stats are live and tweakable, personality is word scales, the back-and-forth is open-ended, only "Begin the tale" ends it, and canon is offered as suggestions.
4. **It absorbs B and C.** The margin is B's conversation. The chips are C's cards, offered only where the player hasn't decided.

## The dwarf, done right (example)

**Before**, tonight on prod (from Case's description, paraphrased):

> **You:** surly dwarven ex-smith, warhammer warrior, passion for cooking
> **GM:** offers Miner or Soldier.
> **You:** I think he should be an ex-miner
> **GM:** offers Miner or Soldier again.
> **Slip:** Origin not chosen. Every scale "—".

**After**, in Direction A (example text):

> **GM:** Here begins a tale. Who will you be?
> **You:** surly dwarven ex-smith, warhammer warrior, passion for cooking
> **Page, same turn:** People: Dwarf ✒ "dwarven". Calling: Warrior · warhammer ✒ "warhammer warrior". Past: Laborer ✒ "ex-smith" (not on Tin Valley's list; Laborer drives the numbers). Skills: Melee Combat, Smithing, Cooking. Guarded and private, from "surly". Look, story and three names offered as the GM's suggestions.
> **GM:** A surly dwarf, a warrior with a warhammer, once a smith, and a cook. All of it is on the page. Tin Valley has no smith among its pasts, so I kept your word, put Smithing on his sheet, and set his past to Laborer for the numbers. He still needs a name; I put three by it. What made him put the hammer down?
> **You:** I think he should be an ex-miner
> **Page, same turn:** Past: Miner ~~Laborer~~ ✒ "ex-miner". CON 16 → 17 (+1 miner). Smithing kept, with "Keep Smithing / Drop it" beside it.
> **GM:** Ex-miner it is. His past now reads Miner, and the seams gave him one more CON. Do you want him to keep the smithing as well, or drop it?

The names (Bromrik Bronzebrow, Thurdin Coalheart, Gardal Ironhammer) are built from the dwarf prefixes, suffixes and clans in `docs/worlds/merovingia/game-system.json`. The story hooks name only places and people that exist in `priv/adventures/tin_valley/` (the Valley Inn, Hilde Brask's forge, the old adit).

**Copy, before and after.**

| Where | Before (live) | After (A) |
|---|---|---|
| Empty part | "Origin not chosen", "—" | Never empty: the GM's suggestion, marked "❧ GM's suggestion" |
| Player's own choice | Not shown until the GM agrees | "✒ your words · 'ex-miner'" on the same turn |
| The end | GM offers to settle; turn cap | "Begin the tale", always there. "Only this ends it." |
| Off-canon word | GM swaps in a list item | "Not on Tin Valley's list of pasts. Kept in your words; Laborer drives the numbers." |
| Quill placeholder | "Write your answer…" | "Say more, or ask for anything…" |
| Page header | "The first conversation" | "Who will you be?" |

## The personas through A

From [character-creation-persona-prefs.md](../../character-creation-persona-prefs.md), most important first.

1. **Lotta (identification)** wants to own background, origin and social standing, and to co-write the backstory without endless correction clicks. In A, her words lock those parts. The story is a co-written paragraph she can edit in place, and a correction costs one tap or one line, never a negotiation.
2. **Paul (role-playing)** wants one dramatic entrance, his own concept and voice, no spreadsheets, and no chosen-one cheese. He types a paragraph in the margin and never touches a number. The page fills around his concept and keeps his words verbatim, and he begins. The stats are on the page but he doesn't have to look at them.
3. **Hawk (hard mode)** wants granular control and visible mechanical consequences, and hates uneditable AI output. Every stat shows its reason and moves with ‹ ›. Every GM suggestion is editable, and the sheet is the same one he'll play with.
4. **Lars (adventurer)** wants control where it has impact, AI for flavour, and few screens. It is one page: he sets calling and stats, lets the GM write name, look and story, and presses "Begin the tale". It takes two or three turns.
5. **Ronny (anti-persona)** wants min-maxed stats. ‹ › only moves points between stats, inside the existing 3–18 legal range, so he can shape the character but not inflate it. Don't design the page around him.

## What the system has to guarantee

These are requirements on the system, so that A's promises hold. How to meet them is for the technical diagnosis to decide.

1. **The parts update on the same turn as the player's line, before or with the GM's prose.** The page is filled by structured per-part updates, not by the GM's agreement. (The earlier design held that the GM call should not return numbers, per `docs/call-types.md`. Whether the per-part update comes from the GM call, a separate classify over the player's line, or Elixir is an open question for the technical side, not for this doc.)
2. **Each part records who set it: the player or the GM.** A part the player set can only be changed by the player, in words or by editing. The GM may ask about it but never replace it.
3. **The GM never re-offers something the player declined or replaced** in the same draft, and never offers alternatives for a part the player set.
4. **Off-canon words are kept verbatim** next to the nearest canon id (for example "ex-smith" with Laborer), so the player's words are never lost to a list.
5. **Suggestions come only from canon:** `canon.json` peoples, classes and origins, the world's naming pools, and the adventure's places and people.
6. **Drop the 24-line talk cap (#724).** There is no turn cap and no "offer to settle". Only "Begin the tale" ends it. If the spend cap is hit, the page stays editable by hand and "Begin the tale" still works. Only the GM's margin goes quiet, with a plain line saying so.
7. **The draft is saved after every turn and every edit,** so a reload loses nothing.
8. **"Begin the tale" fills any blank part** with the GM's suggestion and shows the page once more before the seal.

## Decisions (Fredrik, 2026-12-03)

Fredrik, 20:47 Europe/Stockholm, relayed by Case.

1. **Direction A is chosen:** the page that writes itself, with the GM talk in the margin.
2. **No Smith past.** Tin Valley's canon stays as it is. `canon.json` has 12 origins and none is a smith, even though the village has a forge (Hilde Brask). The dwarf's "ex-smith" stays in the player's words; a canon past (Laborer, the nearest) drives the numbers. Smithing can still sit on the sheet as a skill.
3. **Player-written parts keep the player's words, and the nearest canon option drives the numbers.** A player cannot override canon entirely, for example with a people that isn't on the list. The GM says so once.
4. **The 24-line talk cap (#724) is dropped.** Only "Begin the tale" ends it.
