# Fast local checks before a PR; GitHub CI runs the full suite

- **Date:** 2026-12-26, Bobby, issue 1295
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1295)

## Decision

- One full CI run per PR on GitHub Actions is the safety net. Local pre-PR checks are the fast static checks (`mix ci --fast`) plus targeted tests for the touched area (`mix test <files>` or `/workspace/bobby/bin/test.sh --changed`).
- Full `mix ci` stays in the repo unchanged. Run it when someone explicitly wants the full CI suite locally.

## Why

- A full local `mix ci` repeats the full test suite and Dialyzer that GitHub CI runs on the PR. The repeat costs time before each PR.
- The fast static checks catch format, Credo, compile and health problems locally. The affected tests check the touched area. GitHub CI then runs the full `Test` and `Dialyzer` jobs once.
- This replaces the pre-PR part of decision 0041 (run full `mix ci` once before the PR). The rest of 0041 stays: run only the affected tests while working, and CI stays the safety net.

## Alternatives rejected

- Keep full `mix ci` as the default pre-PR gate. It duplicates the full suite that GitHub CI runs.
- Remove full `mix ci`. Someone can still want the full CI suite locally.

## Link to issue/PR

- Issue #1295
