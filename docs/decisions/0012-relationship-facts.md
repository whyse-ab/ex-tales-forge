# Relationship facts: one row per holder and target

- **Date:** 2026-12-12
- **Status:** proposed, built in issue 853
- **Builds on:** [0011, Core objects](0011-core-objects.md)

## Decision

- A relationship is a `character_memories` row of kind `relationship`. The holder is `character_id`. The target is the new nullable `target_character_id`. The score is the new `score` column. A unique index on holder, target and kind keeps one fact per pair.
- The score has its own column. The `weight` column cannot hold it: a weight is never below 0.0, and a score can be negative.
- A fact has the tier `fact`, so recall, compression and fading never read it.
- A pair with no fact has the score 0.0. New sessions write no fact until play moves a score.
- The migration copies the old data into one fact per NPC toward its player character, and removes the `relationship_score` key from `runtime`. The `characters.relationships` column stays, unused, until a later drop.
- The trade price rule lives in one function, `TalesForge.Game.AskingPrice.of/2`. The seller's score toward the buyer sets the price. These values are provisional:
  - score +0.5 or more: 10% off, rounded down to whole copper, and at least 1c off when the price is above 1c;
  - score -0.5 or less: 10% on, rounded up to whole copper;
  - else the listed price.

## Why

One store for one fact. The engine can check a fact without an AI, and the score is asymmetric by design.

## Alternatives rejected

- A dedicated relationships table: it adds a store, and [0009](0009-engine-decides-ais-speak.md) asks for one memory store.
- Keep the score in `weight`: a weight is never negative.
- Keep the old stores beside the facts: the score would have two truths.

## Link to issue/PR

Issue 853.
