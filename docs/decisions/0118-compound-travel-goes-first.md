# Compound travel-and-action turns go to the named place first

- **Date:** 2026-12-24, Bobby, issue 1202
- **Refined:** 2026-12-25, Bobby, issue 1249
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1202)

## Decision

When free text names another place and the turn is a compound travel-and-action turn, `TalesForge.Game.Chronicle.Command.FromAnswers` builds `/go` to the named place.

- The rule applies when `/go` is offered and Jev answers a known place other than the character's place (`elsewhere?/3`), and one of these holds:
  - The #1202 rule: the chosen verb requires a character, and Jev answers no character.
  - The #1249 rule: the player's free text explicitly asks to travel. This rule applies also when Jev answers a character who is here, and also when the chosen verb is `/say`.
- Elixir finds explicit travel with a small, pure text check. The check matches travel phrasing at the start of the text or of a clause, such as "go to", "walk to", "head to", "head over to", "head back to", "travel to", "move to", "return to", "back to" and "enter". Word boundaries keep words such as "entertainment" and "center" out of the match.
- The turn keeps the chosen verb when Jev answers no place, or the place is the character's place.
- The turn keeps the chosen verb when Jev answers a character and the text only mentions another place. For example, "ask Osric about the smithy" stays `/say`, and "give Osric the letter from the Valley Inn" stays `/give`.
- Elixir decides this from the slot answers and the free text. It makes no extra Jev or LLM call.

## Why

- A chronicle turn plays one command. Travel first keeps that rule and takes the player to the place of the action.
- Before #1202, the turn asked "Give them to whom?" and left the player at the old place, so the next line reached the wrong character.
- With one other character here, the character fallback could give the item to the wrong character.
- Before #1249, "go to the smithy and ask Osric about the ledger" stayed in Market Square, because Osric was here and `/say` has an optional character. The GM then narrated the walk to Brask's forge while the player stayed in Market Square.
- A check for explicit travel phrasing keeps normal conversation that mentions another place on the chosen verb.

## Alternatives rejected

- Play two commands in one turn (travel, then the action on arrival), which breaks the one-command-per-turn rule.
- Ask Jev again which command comes first, which adds a model call to a case that Elixir can decide.
- Route to `/go` on any place answer when the character is here. This would move the player on "ask Osric about the smithy".

## Link to issue/PR

- Issue #1202
- Issue #1249
