# Real leave: a character whose mind picks leave moves to an adjacent place

- **Date:** 2026-12-25, Bobby, issue 1250
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1250)

## Decision

When the mind of the addressed character picks `leave`, the character really leaves. Deterministic Elixir moves the character along one route to an adjacent place on the chronicle. This continues the character mind loop ([0116, Character mind loop](0116-character-mind-loop.md)).

- **Destination:** `TalesForge.Game.CharacterVoice.MindStep.Leave` picks the destination. The current place is the character's latest chronicle `at` fact. The adjacent places are `Movement.exits/2` on the chronicle world. The character's `default_location_id` wins when it is adjacent and is not the current place. Otherwise the destination is `Movement.way_out/2`, else the first adjacent place. With no adjacent place, the character stays.
- **Before the reply:** `MindStep.for_turn/3` runs inside `Prompt.build/1` and writes nothing. It puts the destination on the mind step as `:leave`. `CharacterVoice` adds one line inside `## Your mind right now`, for example "You leave now and go to Tin Valley village." The static `## You` prefix stays byte-identical. On a social roll turn, the GM writes the reply, so a per-turn GM section gives the GM the same fact. The GM prompt stays the same on turns with no leave.
- **With the turn:** `Prompt.build/1` books the same `move` and `at` facts that `/go` books, with the leaving character as `who`. The move has `ticks` 0, because the turn already costs its own time. `Records.Persist.Facts` writes the facts in the turn transaction. A failed reply writes nothing, so it moves nobody.
- **Stored places:** after the turn commits, `Leave.follow/2` calls `Chronicle.Move.follow/3`, the same path as a `/go` move. It updates the character's `characters.location_id` and `world_state["present_npcs"]` at the player's place. With 0 ticks the world clock stays, and the player's world step stays off.
- **Trace:** `mix character.talk` prints one line, for example `leave: Valley Inn -> Tin Valley village`, or `leave: stays, no route`.

## Why

- Before this change, the reply could describe the character walking out, but the character stayed. The prose and the world did not agree, and the player could not follow.
- The chronicle `at` fact stays the truth of where a character is, and `/go` stays the model for a move.
- Zero authoring: no new authored fields.

## Known edges

- `leave` can stay the saved strategy on later turns. If the player follows and presses again, the character can leave again.
- On the leaving turn, the lead step still sees the character as present, because the move is written at persist.

## Link to issue/PR

- Issue #1250
- Decision [0116, Character mind loop](0116-character-mind-loop.md)
