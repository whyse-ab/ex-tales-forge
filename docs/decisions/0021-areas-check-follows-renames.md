# The areas check follows module renames

- **Date:** 2026-12-14, proposed by Bobby in issue 896 (Fredrik's merge agrees)
- **Status:** proposed
- **Builds on:** [0014, Health check follows module renames](0014-health-check-renames.md), [0019, The area boundary check is a mix task with a shrink-only allowlist](0019-areas-check-mix-task.md)

## Decision

- `mix areas.check --base REF` reads the allowlist at REF with the module renames of `Mix.Tasks.Health.Check.Renames`. A renamed module in an allowlist entry is not a new entry.
- `TalesForge.Accounts.AdminPaths` is a public module of the Accounts area, next to `TalesForge.Accounts`. The router and `TalesForgeWeb.AdminRedirectController` read the old admin paths. Before issue 896 the module was in no area, so these calls were not violations.

## Why

Issue 896 moves the Accounts modules under `TalesForge.Accounts` and renames the module in 26 allowlist entries. The check compared the entries as text, so each renamed entry was a new entry, and CI failed. With the module of the old admin paths in the area, the router and the redirect controller made 2 new violations. The list may only shrink, so a new pair needs Fredrik's OK.

## Alternatives rejected

- 26 renamed entries and 2 new pairs with Fredrik's OK in the PR: the list grows only on paper, and each later move PR needs the same OK.
- Keep `admin_paths.ex` out of the Accounts folder: the issue puts it in Accounts.

## Link to issue/PR

Issue 896.
