# Bought items, also served stock, go into the character inventory

- **Date:** 2026-12-18, Bobby, issue 1056
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1056)
- **Builds on:** [0073, The innkeep lets a room for the night as served stock](0073-innkeep-lets-a-room-for-the-night.md)

## Decision

- A bought item goes into the buyer's inventory, in the `/buy` path and in the `/accept` path. This holds for served stock too, such as ale and stew.
- The room for the night (`room_night`) is served stock (0073), and the character carries no room. It stays out of the inventory.

## Why

- A served item went to "gone" on a buy. The coins moved, but the Character tab showed no ale or stew (Fredrik, 2026-12-18: bought items, including ale and stew, go into the character inventory for now).
- Eating or drinking an item from the inventory is a later step.

## Alternatives rejected

- Keep served stock out of the inventory: the player pays and sees no item.
