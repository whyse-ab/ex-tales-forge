# mix ci runs the CI checks locally

When to run it is replaced by [0041](0041-full-suite-once-per-pr.md): once per PR, right before opening it, not before every push.

- **Date:** 2026-12-15, Bobby, issue 943
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 943)

## Decision

- `mix ci` runs every check and reports them all. It does not stop at the first failure.
- `mix ci` mirrors CI. It does not replace CI. CI stays the source of truth. A drift test keeps the checks of `mix ci` in step with the CI Test and Dialyzer jobs.

## Why

One round must show everything to fix (Fredrik, 2026-12-15: cut the CI rework loop). Each CI failure costs a push, a CI wait and a fix. CI keeps its parallel jobs and caches.
