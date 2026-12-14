# Reading a relationship score is a public query on Characters

- **Date:** 2026-12-14, Fredrik's decision in issue [#856](https://github.com/whyse-ab/ex-tales-forge/issues/856)
- **Status:** decided
- **Builds on:** [0019, The area boundary check is a mix task with a shrink-only allowlist](0019-areas-check-mix-task.md), [0021, The areas check follows module renames](0021-areas-check-follows-renames.md)

## Decision

- `TalesForge.Characters.Memory.Relationships` is a second public module of the Characters area, the same way `AdminPaths` is a second public module of Accounts. No allowlist entry is added; the allowlist only shrinks.

## Why

Issue 856 makes the `relationship` facts the only store of the score. The trade price in `TalesForge.Turn.Trade.Offer` reads the seller's score from its fact. A call through the `Characters` module makes a cycle (Characters → Turn.Trade.Inventory → Offer → Characters), and `health.check` allows no new cycle. A direct call failed `areas.check`. The public declaration lets other areas read the score through `Relationships` with no cycle and no exception.

## Out of scope

Characters depends on `Turn.Trade.Inventory`, which is the wrong direction and the real cause of the cycle. It gets its own issue later.

Link: [#856](https://github.com/whyse-ab/ex-tales-forge/issues/856)
