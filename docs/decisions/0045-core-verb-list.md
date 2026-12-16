# Player commands follow the traditional MUD core verb list

- **Date:** 2026-12-16, Fredrik and Case
- **Status:** accepted (Fredrik, in chat, 2026-12-16)
- **Builds on:** [0031, The engine is an old-school MUD; AI is for player delight](0031-mud-engine-ai-for-delight.md), [0035, Slash commands declare their grammar](0035-commands-declare-their-grammar.md)

## Context

- Player commands follow the traditional MUD (DikuMUD-style) core set: movement, looking, communication, items and basic utility.
- Items and skills mostly change how about 15–20 core verbs turn out. They rarely need a verb of their own.
- A verb gets its own command only when no core verb fits ([0031](0031-mud-engine-ai-for-delight.md), [0035](0035-commands-declare-their-grammar.md)).

## Decision

### We have

`/go`, `/look`, `/drop`, `/give`, `/buy`, `/sell`, `/ask`, `/offer`, `/accept`, `/decline`, `/leads`, and `/say` (#964, with the `'` shortcut: `'Hello` means `/say Hello`).

### Add next, in player order

1. `/take` (`get`), `/inventory`, `/examine`
2. `/exits`, `/help`
3. `/tell` (`whisper`, private to one person here), `/emote`
4. `/wear`, `/wield`, `/remove`
5. `/eat`, `/drink`, `/rest`

Short aliases (`n`/`s`/`e`/`w`/`u`/`d`, `l`, `i`, `exa`) come as one small issue of their own.

### Skip for now

- `who`, `shout`, `score`, `quit` and `save` (the game saves every turn).
- Combat verbs (`kill`, `flee`, `consider`, ...) until combat is designed.

## Rules

- Commands use English prepositions (`/give 2 rations to brenna`), no flags.
- Each verb declares its grammar ([0035](0035-commands-declare-their-grammar.md)).
- A verb books facts, and the AI only narrates.

Decided by Fredrik on 2026-12-16.
