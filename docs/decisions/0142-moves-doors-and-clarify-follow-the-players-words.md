# Moves, doors and clarify questions follow what the player said

- **Date:** 2026-12-27, Bobby, issue 1312
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1312)

## Decision

- A clarify question offers only readings the player's words support. A second reading "go to <place>" stays only when the words mention that place or are a way-out phrase. Otherwise the question offers the top reading only.
- Looking for or walking up to a character is about that character, not travel to a place. Free text that Jev reads as `/go` to a place, while the player's own words name a character here and no place, turns to that character through `Commands.Go.Character`. "Locate" or "find" a character who is elsewhere tells where that character is, from the chronicle, and moves nobody.
- Player-facing text uses plain names, never ids ("Old mine tunnel", not "adit"). The GM prompt gets the plain name of a target place.
- "Open door", "open the door and enter" and "go in" at the door of a child place go into that place. Inside a place with a way out, "open the door" goes out.
- A refusal is narrated in the current place, with the people the chronicle has there.

## Why

- In the playtests of 26-27 Dec, clarify questions offered "go to Old mine tunnel" on talk that never mentioned it, "Locate Elin" was read as a move to another place, "Open door and enter" outside the inn did not go in, refusal prose invented corridors and chambers, and Ness Corrow was called "his".

## Alternatives rejected

- Add a second `/go <character>` path beside `Commands.Go.Character`.
- Add present characters as Jev move targets.

## Link to issue/PR

- Issue #1312
