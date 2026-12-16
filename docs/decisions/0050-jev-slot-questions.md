# Jev reads free text with slot questions in one call

- **Date:** 2026-12-16, Bobby, issue 977
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 977)

## Decision

- Jev reads free text with slot questions in one call (`TalesForge.Game.Chronicle.Talk.Read.questions/1`). The line-per-combination catalogue is gone.
  - "What verb?": one option for each offered verb of `Commands.all/0`, with example phrasings, plus none. None is a gesture or an action with no command. The question says that talking to someone is `/say`.
  - "Directed at whom?": the people here, plus nobody.
  - "What item?": the items, plus "1 copper" when a verb takes coins, plus nothing.
  - A hook question and a place question, each only when an offered verb uses that slot type.
- Elixir builds the command from the grammar of the verb and the slot answers, in the grammar's order and with its prepositions (`Talk.Read.line/2`). A slot answer that the verb does not use is ignored. A missing argument stays out, so the engine asks or refuses. The engine still decides what is allowed.
- When Jev names nobody, a person argument takes a fallback from structured state only: the seller of the open offer, else the one other person here. Elixir does not read names from free text.
- `Commands.Say.with_words/2` still fills the words of `/say`.
- While an offer to the actor is open, a short yes ("ok", "yes", "yeah", "yep", "aye", "sure") is `/accept` and a short no ("no", "nah", "nope", "no thanks") is `/decline`, in Elixir, with no Jev call (`Talk.Read.answer/3`). With no open offer, these words are speech.
- Players and NPCs use the same read (`Talk.Read.pick/3`).
- `gold.command` in the `mud_speak` eval stays the built line with no `/say` words, as before.

## Why

- The option lists add up instead of multiplying. The old catalogue had one line for each combination of a verb's values: `/ask` was people × hooks, and `/give`, `/buy` and `/sell` were items × people. The Valley Inn with 3 people had 248 lines, and each extra person added 67. Over 254 options, Jev made no call and free text did nothing. Now a scene with 10 people and 20 items has 11 person options and 22 item options.
- Known structured input is an Elixir function, and unstructured input is Jev's job (the call-type rule in `docs/principles.md`).
- On the `mud_speak` set, the score went from 43/85 to 83/85.
- Fredrik, 2026-12-16: "when the solution gets complicated, we are solving the wrong problem."
- Issue [#977](https://github.com/whyse-ab/ex-tales-forge/issues/977).
