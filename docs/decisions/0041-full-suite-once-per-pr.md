# The full test suite runs once for each PR

- **Date:** 2026-12-15, Bobby, issue 954
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 954)

## Decision

- Run `mix ci` once, right before opening the PR, not on each push. Do not open the PR until it is green.
- While working, run only the affected tests: `/workspace/bobby/bin/test.sh --changed` or `mix test <files>`.
- Rerun the full suite only after a code change that is meant to fix full-suite failures.
- CI stays the safety net for every push. `mix ci` still mirrors CI and does not replace it (decision 0036).

## Why

On big builds the full suite ran many times for one PR (issue 925: 17 times, issue 949: 14 times). Each run costs time and credits. Fredrik (2026-12-15): the full suite runs once for each PR; only the changed tests run while working; CI is the safety net.
