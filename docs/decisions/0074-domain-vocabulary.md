# Domain vocabulary

- **Date:** 2026-12-18, Bobby, issue 1051
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1051)
- **Builds on:** [0024, Module names say what the thing is in the game](0024-domain-names.md), [0039, The facts-first record is the Chronicle](0039-ledger-is-the-chronicle.md)

## Decision

- Fredrik, 2026-12-18: Define [docs/vocabulary.md](../vocabulary.md) now, enforce it on new PRs, and refactor existing synonyms only when touching an area or fixing duplicated logic (Option A).
- The vocabulary lists 20 domain concepts. Each concept has one word, a one-line meaning and the words to avoid.
- Core picks: `game`, `character`, `place`.
- New code uses these words. A new domain concept goes into `docs/vocabulary.md` in the same PR.
- Existing code changes to these words step by step. There are no mass rename sweeps.

## Why

- The code and docs use several words for one concept, such as `session`, `location` and `npc`. One word for each concept makes the code easier to read and to change.
- Option A stops new synonyms at once and keeps refactoring work small.

## Alternatives rejected

- Rename existing modules, variables and tables in one sweep: this is a large change with high risk, and it is out of scope.

## Link to issue/PR

- Issue [#1051](https://github.com/whyse-ab/ex-tales-forge/issues/1051)
- [docs/vocabulary.md](../vocabulary.md)
