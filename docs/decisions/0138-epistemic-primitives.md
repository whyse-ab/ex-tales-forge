# Epistemic Chronicle primitives: Observe and Tell

- **Date:** 2026-12-26, Fredrik and Case, issue 1304
- **Status:** agreed (2026-12-26)
- **Builds on:** [0132, Physical-world Chronicle primitives and resolution gates](0132-physical-world-primitives.md), [0060, Out-of-sight things are hidden until revealed](0060-out-of-sight-things-are-hidden-until-revealed.md)

## Decision

Keep world truth and character knowledge separate. Model what a character learns with two epistemic primitives, `Observe` and `Tell`, crossed with the resolution gates of 0132 (`direct`, `consensual`, `contested`).

### Builds on

- 0132 crosses physical-world primitives with the resolution gates `direct`, `consensual` and `contested`. The epistemic model uses the same gates.
- 0060 (`Containers.Sight`) marks a thing out of sight with a `hidden` fact. A `revealed` fact for one character, `%{"fact" => "revealed", "thing" => id, "who" => character}`, brings the thing into sight for that character.
- 0060 already says: "A later search verb will book it too."

### Core separation: world truth and character knowledge

- World truth is the chronicle facts.
- Character knowledge is lightweight. Open facts in a character's current place are visible to that character by default.
- Book knowledge facts, such as `revealed` or `knows`, only for things that are not obvious: hidden finds, witnessed events, rumours and claims.
- Tag each knowledge fact with how the character learned it: `saw`, `heard` or `told`.

### Axis 1: Two epistemic primitives (how knowledge moves)

1. **`Observe` (world to mind)**
   - A character learns from the world.
   - `direct` for open things in the current place.
   - `contested` for **searching** hidden things, and for **eavesdropping** across a boundary.
   - `contested` also covers **hiding**. Hiding marks a character or an item as concealed, so other characters' `Observe` becomes contested.
2. **`Tell` (mind to mind)**
   - One character passes a claim, true or false, to another character. The claim carries the tag `source: speaker`.
   - `consensual` when the listener takes the speaker's word.
   - `contested` when the listener doubts the speaker.
   - Witnesses that carry rumours follow `Observe`, then `Move`, then `Tell`.
   - Lying is `Tell` with a false claim. A later `Observe`, or a trusted `Tell`, catches the lie when it contradicts the claim.

### Axis 2: The resolution gates of 0132 (how an attempt commits)

1. **`direct`**: the thing is open in the current place, so the character observes it at once.
2. **`consensual`**: the listener takes the speaker's word, so the claim passes.
3. **`contested`**: something resists (a hidden thing, a boundary, concealment, or a doubting listener), so a check decides.

### Searching (Option 1, agreed by Fredrik 2026-12-26)

- A hidden thing can carry an optional hiding spot (for example `"behind the counter"`) and a difficulty.
- A broad search (`"I search the place"`) works with a standard check. It allows one broad sweep per place until something changes. It draws notice from the characters present.
- A targeted search names where or how the player looks. It gives a bonus, or reveals the thing directly when the words match the hiding spot. A try at a new spot counts as a fresh try.
- The search check uses `insight`, the skill that the engine already maps search words to. `Mechanics` and Jev both map "search" to `insight`.

### Anti-leakage rule

- Build a character's prompt (the narrator and each character's reply) only from what that character can see or knows.
- Never build it from raw hidden world facts.

### Phasing

Each phase is a later issue:

1. Searching for hidden items and containers.
2. Eavesdropping and hiding.
3. Witnesses carrying rumours (`Observe`, `Move`, `Tell`).
4. Lying and contradiction detection.

## Why

- The coming work on searching, hiding, eavesdropping, rumours and lies needs one small model instead of separate handlers.
- World truth and character knowledge answer different questions. A fact can be true in the chronicle and still be unknown to a character.
- Crossing `Observe` and `Tell` with the resolution gates of 0132 keeps one mental model for physical changes and for knowledge.

## Alternatives rejected

- Give each knowledge verb its own handler and its own knowledge store.
- Book a knowledge fact for every open fact in the current place. Open facts are visible by default, so knowledge stays lightweight.
- Let a broad search repeat in the same place, or give no reward when the player names where or how they look. Option 1 keeps one broad sweep and rewards a targeted search.

## Link to issue/PR

- Issue #1304
