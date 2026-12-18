# A static starting mission line shows under the Play header

- **Date:** 2026-12-17, Fredrik, issue 1037
- **Status:** accepted

## Decision

- An adventure pack may set an `objective` line in the front matter of `adventure.md`.
- `TalesForge.World.Pack` reads `objective` into the starting world state as `"objective"`.
- The Play page shows one compact pinned line (`Goal` label and text) right under `play_header`.
- A pack with no `objective` shows no mission line.
- The starting line stays static for now. Dynamic updates, a quest journal and Chronicle objective facts come later.

## Why

- Players need to see from the first turn why they are in Tin Valley, without opening the Scene bottom sheet on a phone.
- A single static line ships quickly and tests the UI placement before we build dynamic Chronicle or Jev quest tracking.

## Alternatives rejected

- Dynamic objective updates with Jev and Chronicle facts in the same slice: larger scope before we verify the pinned line in play.
- A quest journal tab: adds UI weight that a single starting line does not need.
