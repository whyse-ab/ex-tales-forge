# Plain story prose and visible item appearances

- **Date:** 2026-12-23, Bobby, issue 1214
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1214)

## Decision

- Story prose is plain text. We remove Markdown emphasis marks (`**`, `__`) in Elixir (`TalesForge.Game.Prose.plain/1`) instead of rendering them, so the page stays simple and the prose reads as written.
- Prompts ask for plain prose (`TalesForge.Game.Chronicle.Talk` `@narrator` and `priv/prompts/gm_system/output.txt`), and the Elixir cleanup is the safety net on every prose path (chronicle narration, GM and character replies before streaming ends and before persistence, and when stored story entries are read back), because a model can still add marks.
- An item appearance describes only what a character can see. Who wrote a slip is for the player to find out in play.
- Replace in place, with no feature flags or parallel paths.

## Why

- Raw `**` marks broke the book-page reading experience, and adding a Markdown renderer would add complexity and surface area the play page does not need.
- Naming an unmet character in an item appearance leaked identity before the player met or learned of that person in play.

## Alternatives rejected

- Rendering Markdown on the play page: more complexity in the UI for styling the story does not want.
- Relying on prompts alone without Elixir cleanup: models still emit emphasis marks at times.
- A general filter that hides every unmet character name from prompts: out of scope; only the tally slip named one today.

## Link to issue/PR

- Issue #1214
