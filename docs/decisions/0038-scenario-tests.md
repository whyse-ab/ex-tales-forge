# Engine behaviour is tested as command scripts, with no AI

- **Date:** 2026-12-15, Bobby, issue 946
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 946)

## Decision

- An engine test is a scenario: a world, an actor, a script of typed commands, and the replies, facts and refusals we expect. The helper is `TalesForge.Scenario` in `test/support/scenario.ex`.
- A scenario test calls no Jev and no LLM. It sets no Jev read map and stubs no model.
- A scenario test asserts only what the chronicle replies and books. It does not look at the code under the engine.
- Write a scenario test when you add or change a slash command, or a rule that decides what the chronicle books.
- Old tests move to the helper only when someone touches them.

## Why

- Facts first (0025): the outcome of the engine is the facts it books, so the facts are what a test asserts.
- The engine is an old-school MUD, and AI is for player delight (0031). The engine layer can be tested with no AI. Jev and the narration have their own test layers.
- A test that reads only replies and facts keeps working when the code under it is refactored (Fredrik, 2026-12-15).
