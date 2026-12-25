# Offer the adventure's pre-made player character at creation

- **Date:** 2026-12-25, Bobby, issue 1268
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1268)

## Decision

- The creation page of an adventure that has a pre-made player character offers "Play as <name>". Choosing it begins the tale with that pre-made character: its sheet, its inventory and its id. Its portrait then shows on the Character tab.
- A custom character that only shares the name does not get the pre-made portrait, because it is a different character with its own sheet.
- The player can still make a custom character.
- The creation GM talks with the player and does not gate the character. It must not refuse the adventure's own player character name. The creation GM prompt names that character and says the player may play as that character or use that name.

## Why

- A fresh Swords of Tin Valley tale had no way to play Elara Hald. The creation GM called her name one from another tale.
- The portrait is found by the character id. A custom character gets the id `pc_` plus the name, so a matching name is not the pre-made character.

## Alternatives rejected

- Give a custom character the pre-made portrait when the names match. The custom character has its own sheet and inventory.
- Fill the creation page with the pre-made character's parts. Begin would still derive a custom character with a `pc_` id.

## Link to issue/PR

- Issue #1268
