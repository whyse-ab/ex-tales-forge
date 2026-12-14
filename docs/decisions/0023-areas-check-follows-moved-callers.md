# The areas check follows moved caller files

- **Date:** 2026-12-14, accepted by Fredrik in issue 897
- **Status:** accepted
- **Builds on:** [0019, The area boundary check is a mix task with a shrink-only allowlist](0019-areas-check-mix-task.md), [0021, The areas check follows module renames](0021-areas-check-follows-renames.md)

## Decision

- `mix areas.check --base REF` reads the caller path of each base allowlist entry at its new path when the caller file moved. A `lib/` file that the base has and that is gone now is found by the modules it defined, under their new names. A moved caller file is not a new entry.
- The code is `Mix.Tasks.Areas.Check.Moves`.

## Addendum: new entries whose target was in no area

- `mix areas.check --base REF` accepts a new allowlist entry only when its target module was defined on REF in a file that no area held. That is an existing call that is newly inside an area because its target moved.
- A new entry whose target module was already inside an area on REF still fails.
- There is no general "approved entry" marker. Fredrik decided this in issue 897 on 2026-12-14.

## Why

Issue 897 moves root files into their areas and renames the caller path in 7 allowlist entries, as the issue asks. Decision 0021 follows renamed modules, not moved caller files, so the check counted the 7 entries as new entries and CI failed. The list may only shrink, so these entries would need Fredrik's OK, although no pair is new.

## Alternatives rejected

- 7 moved entries with Fredrik's OK in the PR: the list grows only on paper, and each later move PR needs the same OK.
- Git rename detection: it misses a file that merges with its siblings, such as `product_api.ex`.

## Link to issue/PR

Issue 897.
