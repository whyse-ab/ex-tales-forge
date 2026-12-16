# Swords of Tin Valley starts at the Valley Inn

- **Date:** 2026-12-16, Bobby, issue 1004
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1004)
- **Builds on:** [0057, Scene setups live in the pack](0057-scene-setups-live-in-the-pack.md)

## Decision

- Swords of Tin Valley is the start of the Tin Valley pack. It is not a second pack. The pack id stays `tin_valley`, and the pack `name` stays "Tin Valley". The player sees the title "Swords of Tin Valley".
- A short prose prologue (`priv/adventures/tin_valley/prologue.md`) tells days 1 to 4: Elin Harrow in Ferrow, the widows' terms, the hired fighters and the pass road.
- Play starts in the Valley Inn common room on the evening of day 4, in scene 1. The situation line says so.
- There is one start and no old path in parallel (hobby mode). All of the change is data in `priv/`. No Elixir code changes.

## Why

- Fredrik, 2026-12-16: play starts at the Valley Inn on the evening of day 4, and Ferrow becomes a playable prologue later.
- Fredrik, 2026-12-16, on issue 1004: the fighters bed down with the wagon in the yard. They stay out of the pack for now and become real people in the later Ferrow prologue.
- After #1001, the scene 1 setup is the normal start of the pack, so a new title, prologue and situation line are all that the start needs.
- Issue [#1004](https://github.com/whyse-ab/ex-tales-forge/issues/1004), [adventure design](../adventures/swords-of-tin-valley.md), [scene 1](../adventures/swords-of-tin-valley/scenes/01-marits-terms.md).
