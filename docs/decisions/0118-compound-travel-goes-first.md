# Compound travel-and-action turns go to the named place first

- **Date:** 2026-12-24, Bobby, issue 1202
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1202)

## Decision

When free text names another place and an action for a person who is not here, `TalesForge.Game.Chronicle.Command.FromAnswers` builds `/go` to the named place.

- The rule applies when Jev answers a place, `/go` is offered, the place is a known place other than the actor's place, the chosen verb requires a person, and Jev answers no person.
- The turn keeps the chosen verb when Jev answers no place, the place is the actor's place, or Jev answers a person.
- Elixir decides this from the slot answers. It makes no extra Jev or LLM call.

## Why

- A chronicle turn plays one command. Travel first keeps that rule and takes the player to the place of the action.
- Before, the turn asked "Give them to whom?" and left the player at the old place, so the next line reached the wrong person.
- With one other person here, the person fallback could give the item to the wrong person.

## Alternatives rejected

- Play two commands in one turn (travel, then the action on arrival), which breaks the one-command-per-turn rule.
- Ask Jev again which command comes first, which adds a model call to a case that Elixir can decide.

## Link to issue/PR

- Issue #1202
