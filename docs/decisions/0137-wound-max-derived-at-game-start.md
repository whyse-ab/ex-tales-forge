# Max wounds is derived from Mechanics.wound_max/1 at game start

- **Date:** 2026-12-26, Bobby, issue 1303
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1303)

## Decision

- `Mechanics.wound_max/1` is the one source of a character's max wounds.
- The `wound_max` stored for the player character at game start is derived from it, in `Sessions.create_session/1`, after the pre-made or created character is placed. It is never trusted from an adventure file.
- The fix is at game creation, not in the display, so every reader of the sheet sees the same value from arrival onward.

## Why

- The pre-made Elara Hald showed `0/3 wounds` on arrival, from the adventure file, and `0/4 wounds` after the first turn, when the vitality step stamped the cap from her CON 12.

## Alternatives rejected

- Change the display to compute the max. Other readers of the sheet would still see the stored value.
- Trust the adventure file and keep it correct by hand. A file can drift from the rule again.

## Link to issue/PR

- Issue #1303
