# Curated human-speak playtest library in docs/testing/human-speak.md

- **Date:** 2026-12-26, Bobby, issue 1280
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1280)

## Decision

- Keep the human-speak playtest library at `docs/testing/human-speak.md`, matching `docs/testing/` and kebab-case naming in `docs/`.
- Organize the library by anonymized player habit and style pattern, with 2–3 short examples per pattern, rather than raw turn logs.

## Why

- Playtesters and Gentry need genuine human phrasing, casual grammar, and tabletop habits rather than clean AI prose.
- A compact pattern library fits comfortably in Gentry's context window and keeps player handles, account ids, and raw game logs out of the repository.

## Alternatives rejected

- Store raw game logs in the repository. Raw logs bloat context and risk leaking player-identifying details.
- Keep the patterns only in Gentry's bot prompt. A repository file lets human testers and Gentry share one source of truth and graduate broken patterns into `test/fixtures/intent_eval/mud_speak/items.jsonl`.

## Link to issue/PR

- Issue #1280
