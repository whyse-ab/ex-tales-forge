# /say is a core verb: the chronicle books what was said

The rule for a `/say` with no person named and more people here is replaced by [0061](0061-a-say-with-no-target-is-said-to-the-room.md): the words go to the room.

- **Date:** 2026-12-16, Bobby, issue 964
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 964)

## Decision

- `/say <words> [to <person>]` is a core command of `TalesForge.Game.Chronicle.Commands`. It has the English preposition `to` and no flags ([0035](0035-commands-declare-their-grammar.md)).
- The engine books one `said` fact (`speaker`, `listener`, `words`) and uses one tick. The words keep the case and the punctuation as typed (the grammar type `:words`).
- The person is the text after the last "to" when it names a person. Else all the text is words ("Welcome to the inn").
- The listener is optional only when exactly one other person is here. With more people here, the engine refuses and does not guess. A listener who is not here is refused. A refusal books one `chronicle.refusal` and uses no tick.
- The listener answers in a turn, as for `/ask` ([#899](https://github.com/whyse-ab/ex-tales-forge/issues/899)). The said fact is booked first ([0025](0025-facts-first-prose-after.md)), and the turn puts the words in the listener's NPC context. There is no second reply engine.
- Jev's catalogue has one line `/say to <person>` for each person here. When Jev picks it, the code adds the speaker's own words, unchanged. Jev never writes or edits the words.
- Jev's catalogue lists only the people here. With every person of the world, the Tin Valley catalogue had 707 lines. One Jev pick takes at most 254 options, so the pick raised and the play page crashed on every free text line.
- A leading `'` is a shortcut for `/say`: `'Good evening` is `/say Good evening`, and `'Hello to brenna` is `/say Hello to brenna` (decision 0045, PR [#966](https://github.com/whyse-ab/ex-tales-forge/pull/966)).
- Players and NPCs use the same command.

## Why

- The chronicle knows what was said, so NPC memory and exchange history can read it later. Speech is not a side effect of the turn.
- Fredrik's bug report (2026-12-15): "Good evening, mam" and "Hello" to Brenna started no turn and showed a brief error.
- Case, 2026-12-15, from that report and the design agreed in chat.
- Fredrik, 2026-12-16: add the `'` shortcut.
