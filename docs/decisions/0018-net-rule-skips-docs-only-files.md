# The Kaizen net rule skips docs-only files

- **Date:** 2026-12-13, agreed by Fredrik
- **Status:** accepted
- **Builds on:** [0014, Health check follows module renames](0014-health-check-renames.md)

## Decision

- The Kaizen net rule in `mix health.check` compares the code of each touched file at the base and on the PR.
- It removes `@moduledoc` and `@doc` before it compares. Whitespace, comments and line numbers do not count.
- A file with the same code after this step is a docs-only file. The net rule and the per-file cap skip it.
- A file with a code change still counts, also when the same PR changes its docs.
- `Mix.Tasks.Health.Check.Files.code/1` does the comparison.

## Why

Issue 889 adds moduledocs to 11 public modules and changes no code. Their ABC sum stayed at 950, and the net rule needs at least 1 less. A docs PR must not need a code change.

## Alternatives rejected

- Skip only files with a `@moduledoc` change: a `@doc` change has the same problem.
- Lower the ABC of one touched function: a code change in a docs PR.
- Merge with a red check.

## Link to issue/PR

Issue 889, PR 893.
