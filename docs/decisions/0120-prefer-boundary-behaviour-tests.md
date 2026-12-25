# Prefer boundary behaviour tests over internal unit tests

- **Date:** 2026-12-25, Bobby, issue 1253
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1253)

## Decision

Prefer fast in-process behaviour tests at the turn or LiveView boundary over unit tests of internal helper modules.

- Call real entry points such as `Talk.player/3` or `PlayLive` with stubbed LLM and Jev calls, and assert player-observable outcomes (`Chronicle` facts, `Present`, replies).
- Keep pure unit tests and `iex>` doctests focused on tricky pure rules, math or parsers (such as coin math, `Mind` transitions or AST checks).
- Implement every player-level scenario from an issue's `## How to test` section at the real boundary without weakening it or replacing it with an internal-helper test.

## Why

- Unit tests on internal helper modules lock in implementation details and hurt ETC.
- Internal unit tests miss wiring bugs. Issue `#1202` passed unit tests on `FromAnswers`, while live play still broke until `#1249`.
- Fast in-process boundary tests stay deterministic and finish in milliseconds while testing real player behaviour.

## Alternatives rejected

- Separate test PRs. Having Case write concrete player-level scenarios in `## How to test`, Bobby implement them at the boundary, and `Granska PR` verify them gives strong independence without doubling PR round-trips.
- Adding browser or live-LLM tests to CI. Playtest adversarial testing stays with Gentry.

## Link to issue/PR

- Issue #1253
