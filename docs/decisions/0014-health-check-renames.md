# Health check follows module renames

- **Date:** 2026-12-12, agreed by Fredrik
- **Status:** accepted, temporary
- **Builds on:** [0013, Fewer files](0013-fewer-files.md)

## Decision

- `mix health.check` reads the base's function debt under the new module name. The list of old and new names is `Mix.Tasks.Health.Check.Renames`.
- Debt that moves with a module stays the same: it is not new debt. Worse scores and new functions without a spec or doc in the same module still fail.
- Remove the list when the AI area follow-ups have paid down the debt under the new names.

## Why

Issue 861 moves modules and changes no function body. The ratchet keys debt by module name, so it counted 46 moved functions as new debt. The other ways out were to split 6 functions and write 40 specs in a move PR, which mixes two kinds of change.

## Alternatives rejected

- Split the 6 long functions and add 40 specs in the same PR: a move PR with body changes.

## Link to issue/PR

Issue 861.
