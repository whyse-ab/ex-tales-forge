# Free-text speech reaches /say, and yes or no to an open offer reaches /accept or /decline

- **Date:** 2026-12-16, Bobby, issue 977
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 977)

## Decision

- While an offer to the actor is open, a short yes ("ok", "yes", "yeah", "yep", "aye", "sure") is `/accept`, and a short no ("no", "nah", "nope", "no thanks") is `/decline`. Elixir decides this before Jev (`TalesForge.Game.Chronicle.Talk.Read.answer/3`). With no open offer, these words go to Jev as speech.
- The Jev question says that speech to a person is a say, and that none is a gesture or an action with no command. The none option says the same.
- Jev sees the `/say` line as "say these words to someone here". The code maps it back to the catalogue line `/say`.
- The catalogue leaves the person out of the lines of `/ask`, `/buy`, `/give`, `/sell` and `/say`, and of any other command with a person argument. The code fills the person (`Talk.Read.command/4`): the person here that the text names, else the seller of the open offer for a buy, else the one other person here.
- The listener of free-text speech is the person here that the line addresses (a name at the start, at the end, or after "to"), else the one other person here.
- Typed slash commands keep their grammar. Gestures and actions with no command stay none until `/emote` exists ([0049](0049-jev-mud-speak-eval-set.md)).
- `gold.command` in the `mud_speak` eval rows and the fixture README use the new catalogue lines.

## Why

- On the `mud_speak` set (#976), all 42 misses were Jev answering none, because the question told Jev that talk is none, and the `/say` option did not look like speech.
- The catalogue grew with every person (67 lines for each person in the Valley Inn). Over 254 options, the Jev pick makes no call and answers none.
- Fredrik, 2026-12-16: fix speech and yes/no picks next, judged by the `mud_speak` eval; include the option-limit headroom.
- Issue [#977](https://github.com/whyse-ab/ex-tales-forge/issues/977).
