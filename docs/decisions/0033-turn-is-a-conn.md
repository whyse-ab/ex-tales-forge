# A turn is a conn, and a refused or failed turn halts

- **Date:** 2026-12-15, Bobby, issue 929
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 929)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md), [0031, The engine is an old-school MUD; AI is for player delight](0031-mud-engine-ai-for-delight.md)

## Decision

- A turn is a conn: one `%TalesForge.Game.Turn.State{}` struct that each step gets, changes and gives on. The design comes from Kalevala's `Conn` and from `Plug.Conn`. The name stays `Turn.State`.
- Each step reads and writes only the fields it cares about.
- `Turn.run/3` runs two ordered lists of steps with a reduce. *Decide*: premise check, rolls, reactions, place, notice. *Describe*: prompt, GM narration, NPC offer, NPC lead, persist.
- The conn has one `halted` field: nil, `{:refused, reason}` or `{:failed, reason}`. `State.halt/2` sets it, and the first reason stays. `State.halted?/1` reads it.
- The runner skips the steps by structure. No step checks for a halt. A halted conn skips the decide steps. A refused conn runs the describe steps, so the GM narrates the refusal in character. A failed conn skips them too, and `State.result/1` gives its error.
- A refusal is a halt, not a handler hint. The premise check halts the conn with `{:refused, reason}`. The reason is the corrections of the findings. The refused turn gets an outcome with no roll and no change: the world as it was, no events, and an outcome record that shows the action as rejected.
- A failed GM call halts the conn with `{:failed, reason}`.

## Why

A refused or failed turn was data that every later step had to know about. The premise refusal was a `premise_rejected` hint on the handler, and several steps checked for it. A failed GM call was `narration: {:error, reason}`, and the steps after it each had a clause to pass it through. Now the runner owns the skipping. A refused move costs no game time because no step that can move the clock runs.

Other refusals inside the rolls (target, same place, lodging, ledger goods) are still handler data. They can become halts later. Facts on the conn and one single write come in part 2.
