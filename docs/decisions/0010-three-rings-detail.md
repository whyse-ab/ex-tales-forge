# Three rings in detail: distance, time and the wider world

- **Date:** 2026-12-10, agreed by Fredrik
- **Status:** accepted
- **Builds on:** [0009, The engine decides, the AIs speak: three rings](0009-engine-decides-ais-speak.md)

## Context

[0009](0009-engine-decides-ais-speak.md) set out three rings around the player. This decision says how a character ends up in a ring, what a tick is, and how the wider world moves, including things that head toward the player, like an approaching army or a storm.

## Decision

### Principle

The engine decides, the AIs only speak. Each fact has one store, and derived data, such as an arrival time, is never stored. The world moves only while the player plays ([0002](0002-world-moves-only-while-playing.md)). Times are stored in UTC.

### The tick is the world clock

- A tick is world (game) time, not a player turn. All rings run on it.
- A turn moves the clock forward by however long the action takes. A refused move uses no tick.
- A long action, such as resting overnight or travelling, moves the clock many ticks. Rings 2 and 3 settle the elapsed time in one step, since everything is computed from the time that passed.

### Ring membership

A character's ring depends on physical distance to the player character, plus a relevance bump: a recent conversation, an agenda involving the player, or being a quest's target. When a character is promoted to an inner ring, the engine first brings its state up to date.

### Ring 1: closest to the player

- The character or characters the player is interacting with get the advanced character AI with deep context.
- Their behaviour changes immediately, every turn.
- The AI reads state from the database and never writes it.

### Ring 2: the neighbourhood

- Nearby characters and places react to engine events through Elixir functions, deterministic or with weighted dice.
- Jev is used only when there is unstructured text to interpret, such as overheard speech.
- Updates every tick.
- The scene AI is cosmetic: only events the player can perceive, only entities that exist in the system, and its lines are never stored.

### Ring 3: the wider world

Everything here uses fixed rules or weighted dice.

- **Characters** are not simulated tick by tick. On promotion or in a slow sweep, the engine computes what they did over the elapsed time with a seeded random generator, so the result is the same either way.
- **Moving threats**, such as armies and storms, store only their current location, speed and direction. An army also stores a target. They advance on a coarse clock (about once per game hour) from elapsed time. Arrival time is never stored.
- **Warning signs** are derived from distance thresholds between a threat and occupied places (the player's location and the ring 2 neighbourhood): refugees, then smoke, then the army at the gate; wind, then clouds, then rain for a storm. Each threshold fires once, as an event into ring 2.
- **Influence** means changing a threat's speed or direction, for example a wind shift, a burned bridge or a new target. An army rolls weighted dice at decision points such as crossroads.
- **Weather** is a slow state machine for each region, rolling every few game hours. Storms are fronts it sends out.

```mermaid
flowchart TB
  subgraph R3[Ring 3: world, fixed rules or weighted dice]
    subgraph R2[Ring 2: neighbourhood, every tick]
      subgraph R1[Ring 1: character AI, every turn]
        P((Player))
      end
    end
    T[Moving threat: location, speed, direction] -->|warning signs by distance| R2
  end
  R3 -->|characters catch up when promoted| R1
```

## Consequences

- Switching rings must be seamless: a promoted character arrives with its state brought up to date, so it does not feel like a different person.
- Ring 2 is mostly Elixir. Jev appears only where text has to be read.
- Long actions need no special handling in the outer rings, because they compute from elapsed time.

- **Alternatives rejected:** Store arrival times for moving threats (derived data, stale once speed or direction changes). Give ring 3 its own clock that ticks every fixed number of turns. Choose rings by distance alone, without relevance.
- **Link to issue/PR:** [#846](https://github.com/whyse-ab/ex-tales-forge/pull/846)
