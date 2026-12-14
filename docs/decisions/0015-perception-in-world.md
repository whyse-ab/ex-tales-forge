# Perception is part of World

- **Date:** 2026-12-12, agreed by Fredrik
- **Status:** accepted
- **Builds on:** [0010, Three rings in detail](0010-three-rings-detail.md), [0012, Code areas](0012-code-areas.md)

## Decision

- Perception is physics. It belongs to the World area, not to Characters.
- One public module, `TalesForge.World.Perception`, tells what a character perceives from where the character stands. It adds no logic.
- Vision and hearing are senses under it: `TalesForge.World.Perception.Vision` and `TalesForge.World.Perception.Hearing`.
- Character inputs are data. Perception does not call Characters internals.

## Why

The GM gets only what the system calculates that the character perceives (0010). Perception is that calculation. It depends on place, distance and noise, which are World facts. One public module with one file per sense gives fewer files.

## Alternatives rejected

- Perception in Characters: perception depends on the world around the character, not on the character only.
- Hearing as its own `Social` area: it is a second sense of the same calculation.

## Link to issue/PR

Issue 868.
