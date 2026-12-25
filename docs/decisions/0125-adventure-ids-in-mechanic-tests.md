# Generic mechanic tests read adventure content ids from the adventure

- **Date:** 2026-12-25, Bobby, issue 1266
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1266)

## Decision

- In generic mechanic tests, read adventure content ids (player character, start place, characters, items) from the loaded adventure or from shared test helpers.
- Keep literal Tin Valley ids only in tests that verify Swords of Tin Valley content: adventure content checks, prompt fixtures, and Tin Valley acceptance scenarios.

## Why

- Hardcoded ids such as `"elara_hald"`, `"valley_inn"` and `"innkeep"` couple unrelated mechanic tests to one adventure. A rename or edit of adventure content then breaks dozens of tests (approved by Fredrik 2026-12-25).

## Alternatives rejected

- Sweep every test directory in one PR. The first sweep covers `scenario/`, `characters/` and `game/rules/` to prove the helper pattern in one reviewable PR.

## Link to issue/PR

- Issue #1266
