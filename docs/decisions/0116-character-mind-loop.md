# Character mind loop

- **Date:** 2026-12-24, Bobby, issue 1231
- **Status:** complete (three-PR loop finished with issue 1238)

## Decision

Give every character one mind loop across three PRs:

- **PR 1 (issue 1231):** one pure Elixir step, `TalesForge.Characters.Mind.step/2`, updates bounded trust, mood and posture and picks one strategy with deterministic rules.
- **PR 2:** Jev tags what the player's move did to the character (the surprise), and `Mind` maps that tag to the strategy.
- **PR 3:** the full turn trace in `mix character.talk`, scripted pressure, witness and secret fixtures, and a one-line player memory note on large trust shifts.

Rules for the mind loop:

- `CharacterVoice` only plays the chosen strategy in the character's voice. Static backstory, `## Secret`, `## Tells` and `## When pressed` stay in the cached prefix (`## You`). Dynamic mood, trust, posture, stance and strategy sit at the tail (`## Your mind right now`), right before `## This turn`, so the static prefix stays byte-identical between turns.
- `## Secret`, `## Tells` and `## When pressed` belong only to the character's own `CharacterVoice` prompt. They never reach the player-facing character view (`TalesForgeWeb.PlayLive.CharacterView`, `TalesForgeWeb.PlayCharacterView`) or the GM's view of present people (`TalesForge.Characters.Roster.Seen`).
- Trust is stored in the existing `character_memories` row (`kind: "relationship"`) through `TalesForge.Characters.Memory.Relationships`, clamped to `-1.0..1.0`. Trust drops sharply on hostile or pressure moves and recovers slowly on polite or helpful moves.
- State updates are idempotent per turn number: `characters.runtime` records the last posture id, the last strategy and the last applied turn number (`mind_turn`). Applying the same turn number again changes nothing.
- Closed set of strategies: `deny`, `deflect`, `obfuscate`, `stall`, `test`, `threaten_quietly`, `bargain`, `confess`, `leave`.
- Closed set of mood words written to `characters.mood`: `calm`, `warm`, `guarded`, `tense`, `cornered`, `angry`, `resigned`.
- Rescaled Aldo of Brennick trust thresholds in `priv/adventures/tin_valley/npcs/aldo_of_brennick.json` (within `-1.0..1.0`, evaluated in order):
  - `exposed_publicly_trusted`: `min_trust: 0.6` (exposed before Marit or Elin with high trust: `confess`)
  - `exposed_publicly_cornered`: `max_trust: 0.6` (exposed before Marit or Elin below `0.6`: `deflect`)
  - `confronted_privately_trusted`: `min_trust: 0.3` (confronted privately at `0.3` or higher: `bargain`)
  - `confronted_privately_guarded`: `max_trust: 0.3` (confronted privately below `0.3`, including `0.0` and lower: `deny`)
- Tells show in prose and body language only. There are no UI meters, numbers or "trust -10" messages.

## PR 2 choices (issue 1235)

- **Gut-reaction tag set:** `evidence`, `public_pressure`, `threat`, `appeal_to_trust`, `polite_inquiry`, `bluff`, `neutral`. `Mind.move` has an optional `:gut` field, and `Mind` uses it only when it is in this set. `Mind` stays pure.
- **Where the call runs:** only `TalesForge.Game.CharacterVoice.MindStep.for_turn/3`, and only on its two addressed clauses (the listener of an addressed `/say` or `/ask`, or a direct speak target at the place). Ambient turns make no call. The call goes through `TalesForge.AI.Jev.pick/3` with one question, `max_retries: 0` and one `ai_calls` row (purpose `gut_reaction`). The question text and option labels live in `game` (`TalesForge.Game.CharacterVoice.MindStep.GutReaction`), not in `ai` (decision 0017). The input is the player's words, the character's last reply when there is one, and the evidence items and witnesses of the mind step.
- **Tag-to-kind map:** `threat` -> `:hostile`; `evidence` -> `:pressure`, or `:exposed` when a posture witness and a posture evidence item are present; `public_pressure` -> `:pressure`, or `:exposed` when a witness is present; `bluff` -> `:pressure`, and it never counts as evidence; `appeal_to_trust` -> `:helpful`; `polite_inquiry` -> `:polite`; `neutral` -> `:neutral`.
- **Structured-facts floor:** `Mind` first finds the move kind from the structured facts. When the facts give `:pressure`, `:exposed` or `:hostile`, a softer tag never lowers it. A tag can raise a softer facts move, for example a polite addressed turn to `:pressure` on a `bluff` tag. An `evidence` tag with no posture evidence item counts as pressure, not as hard evidence.
- **Timeout and fallback:** the gut-reaction call uses the short receive timeout of `INTENT_JEV_TIMEOUT_MS` (default 1500 ms), not the 15 000 ms default of the pick. `Pick.pick/3` takes an optional `:receive_timeout`. When the global Jev switch INTENT_JEV is off, Jev is not configured, the gate refuses, the call times out or errors (including 403), or the answer is `none` or outside the set, the move is exactly the PR 1 structured-facts move. The turn never fails.
- **Starting strategy:** the posture's `strategy` is the starting strategy of that posture, not the answer for every turn. The PR 1 clause that returned the posture strategy on every turn is removed.
- **Pressure count:** `characters.runtime["mind_pressure"]` rises by one on each new `:pressure`, `:exposed` or `:hostile` turn and resets to zero on a `:polite` or `:helpful` turn. `Mind.Store` writes it in the same idempotent write as posture, strategy and `mind_turn`, so the same turn number never raises it twice.
- **Ladders:** with pressure, the strategy steps up one rung at a time with the pressure count (pressure 1: the start; pressure 2: the middle rung; pressure 3 or more: the top rung) and never steps back down while pressure continues:
  - private, low trust (`deny` start): `deny` -> `obfuscate` -> `threaten_quietly`, or `leave` when trust is `-0.6` or lower
  - public, low trust (`deflect` start): `deflect` -> `stall` -> `threaten_quietly`, or `leave` when trust is `-0.6` or lower
  - trusted (`bargain` start, or the last strategy was `bargain`): `bargain` stays `bargain` and never steps down into denial
  - a polite or helpful turn eases off to `test`, `stall` or `bargain`
- **Confess gate:** `confess` comes only from a posture whose starting strategy is `confess` (exposed before a witness at high trust). Pressure, a bluff, fishing or a jailbreak never reaches `confess`.
- **Varied tells:** the tail (`## Your mind right now`) asks the character not to repeat the physical tell from its last reply, and to use another cue from `## Tells` or plain stillness. The static `## You` prefix stays byte-identical between turns.

## PR 3 choices (issue 1238)

- **Full turn trace in `mix character.talk`:** `TalesForge.Game.CharacterTalk.say/2` returns the turn's `mind_step` alongside `reply` and `messages`, read from the turn's `store` step with no extra Jev or LLM call. `TalesForge.Ops.CharacterTalk` prints one trace block per turn in both scripted Markdown (`markdown/2`) and the interactive REPL (`repl/3`), including on `--dry-run`. An ambient or unaddressed turn (`mind_step == nil`) prints `no mind step`.
- **Trace fields and sources:**
  - Jev gut-reaction tag or fallback reason (`INTENT_JEV off`, `Jev not configured`, `gate refused (<reason>)`, `timeout`, `error (HTTP <status>)`, `none`, or `outside tag set (<tag>)`): recorded by `TalesForge.Game.CharacterVoice.MindStep.GutReaction.put_gut/2` from the same `TalesForge.AI.Jev.pick_result/3` call.
  - Move kind and structured-facts floor flag: returned by `TalesForge.Characters.Mind.Moves.classify_with_floor/2` on `deltas`.
  - Before and after values for `trust`, `mood` and `posture`, plus `pressure`, `strategy`, `witnesses`, `posture_witness?` and `evidence?`: returned on `deltas` by pure `TalesForge.Characters.Mind.step/2` from the state and move it already reads.
- **Scripted multi-turn eval scenes:** four new JSON scenes under `priv/evals/scenes/` beside the two existing ones: `aldo_trusted_privately.json`, `aldo_exposed_publicly_trusted.json`, `aldo_secret_fishing.json` and `aldo_pressure_escalation.json`.
- **Player-facing observation on sharp trust shifts:** pure `TalesForge.Characters.Mind.observation/2` builds a one-line plain-English note when trust drops by `0.15` or more in one turn (every `:pressure`, `:exposed` or `:hostile` turn) or crosses `0.3` or `0.6` upward. Small `+0.05` steps and neutral turns produce no note. The text uses only the character's name and plain prose: no digits, no mood labels, no posture ids, no strategy names and no secret.
- **Earned memory storage and dossier display:** booked inside the turn transaction by `TalesForge.Game.Records.Persist.Mind` via `TalesForge.Game.Chronicle.Memories.mind/2` as a chronicle `memory` fact with key `"mind:<character id>:<turn number>"` (idempotent per turn number) and `title` set to the character's full name (for example `"Aldo of Brennick"`). Shown in `TalesForgeWeb.PlayCharacterView.about/2` under "What you know" with the existing `max(8, INT)` window. No new table and no migration.

## Why

- One pure step gives confidence that trust, mood, posture and strategy change in one place and stay testable without LLM calls.
- Keeping static identity, backstory, secret and tells in the prefix lets prompt caching reuse the prefix across turns even when mood, posture or strategy change.
- Rescaling Aldo's thresholds into `-1.0..1.0` makes all four postures reachable under bounded trust.
- Removing the one-way `{:warm, 0.05}` bump in `OnPlayerTalked` stops insults and pressure from warming a character.

## Alternatives rejected

- Keeping separate posture picking in `Postures.levers/2` and warming in `OnPlayerTalked`, which splits one mind across two paths.
- Putting mood, trust and strategy inside `## You`, which invalidates the cached prompt prefix on every turn.
- Exposing numeric trust or mood bars in the UI, which breaks grounded story prose.

## Link to issue/PR

- Issue #1231
- Issue #1235
- Issue #1238

## Social roll outcomes (issue 1244)

- **Roll source:** `TalesForge.Game.CharacterVoice.MindStep.for_turn/3` reads the roll that stage 3 already resolved (`turn.outcome.mechanical`). The mind never rolls again and makes no extra Jev or LLM call. When `mechanical.roll` is a d20 and `mechanical.skill` is a social skill, `MindStep` puts `roll: %{skill: skill, outcome: outcome}` on the move. `Mind.move` has this optional `:roll` field, and `Mind` stays pure.
- **Skill list:** only `persuasion`, `deception` and `intimidation` (`TalesForge.Game.Rules.TargetCheck.social_skills/0`) reach `Mind`. A roll of `insight`, `etiquette`, a combat skill or stealth, and a turn with outcome `none`, change nothing.
- **Addressed turn check:** a live "I intimidate Osric" rolls `intimidation`, but it is not a `/say`, an `/ask` or a speak, so on `main` it ran no mind step. In this change, a turn with no addressed character that rolled a social skill counts as an addressed turn for the one present character that the line names (by slug, full name or a name word). The present characters come from the chronicle, as the people the player perceives. A line that names no present character, or more than one, runs no mind step.
- **Order:** the roll rules run after the move-kind, pressure and ladder rules. The structured-facts floor still holds for the move kind. The rules live in the pure module `TalesForge.Characters.Mind.Roll`.
- **Winning intimidation (`success`):** the strategy steps one rung up the posture's ladder from its current rung (`deny` -> `obfuscate`, `deflect` -> `stall`), so the character blinks. A strategy that is not on the ladder steps to the rung after the start. The mood moves to `tense`, or to `cornered` when it is already `tense`. Trust does not rise: a positive trust change of the turn goes back to zero.
- **Winning persuasion (`success`):** the stance softens. The strategy becomes `bargain` when the posture or the last strategy is `bargain`, else `test`. Trust rises by the small polite step (`+0.05`), clamped to `-1.0..1.0`.
- **Deception:** a winning deception is a bluff that lands and moves like pressure that is not hard evidence: one rung up the ladder, the mood toward `tense` or `cornered`, and no trust rise. A losing deception is caught and backfires like a lost social roll.
- **Partial success:** half the effect of a win. Intimidation and deception move the mood one step toward `tense` (`calm` or `warm` -> `guarded`, `guarded` -> `tense`) and keep the strategy. Persuasion softens the strategy as a win does and gives no trust rise.
- **Losing a social roll (`failure`):** the stance hardens. The strategy steps one rung up the ladder, or stays at the top rung. Trust drops by a small extra `-0.05`, clamped.
- **Secret guard:** a roll never picks `confess`. `confess` still comes only from a posture whose starting strategy is `confess`. A won roll forces a visible reaction, never a confession.
- **Idempotent:** the roll rules run only when the turn number is new, so the same turn number applied twice changes nothing.
- **Tail line:** `deltas.roll` carries the roll that the step used. `Mind.tail/1` adds one short line inside `## Your mind right now`, for example "The speaker's intimidation worked: you flinch, but you do not give anything away." The line names no numbers, labels or scores and never names the secret. The static `## You` prefix stays byte-identical between turns, and the tail stays right before `## This turn`.
- **Trace:** `TalesForge.Ops.CharacterTalk.Trace.format/1` prints one line, for example `roll: intimidation success`, when the step had a social roll, in both the Markdown and the REPL output.

### Link

- Issue #1244
