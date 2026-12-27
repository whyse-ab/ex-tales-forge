# Keep the character the player is talking with as the one who answers

- **Date:** 2026-12-27, Bobby, issue 1309
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1309)

## Decision

- The `said` listener is the one source of who the player talks to. The intent target from Jev is not used for the reply.
- A name or role in the player's words wins over the person Jev read.
- Walking over to a character in the same place is a change of conversation partner, not travel.

## Why

- When a narration guard replacement spoke as the first present trader instead of the turn's `said` listener, the player heard the innkeeper answer words aimed at another character.
- When Jev returned a stale or wrong person answer, or when the menu fallback filled a missing person, it overruled explicit names, roles, and the ongoing conversation partner.
- Typing `/go to <character here>` or `/go socialize with <character here>` was refused as an unknown place instead of turning to that character.

## Alternatives rejected

- Read the intent target from Jev for guard replacements instead of the chronicle's `said` listener.
- Treat `/go` to a present character as grid walking instead of a conversation-partner change.

## Link to issue/PR

- Issue #1309
