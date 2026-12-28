# Reuse saved base results in mix health.check

- **Date:** 2026-12-28, Bobby, issue 1326
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1326)

## Decision

- Fredrik approved on 2026-12-28: speed up `mix health.check` by saving the base-commit analysis results and reusing them until the base commit changes.
- Only the base results are saved. They depend only on the base commit, `MIX_ENV` and the toolchain, while the current side depends on the working tree.
- The base is measured by the health check code at the base commit, in the base worktree. So the base commit covers the checker, its configuration and its dependencies, and a checker change in the working tree does not invalidate saved base results.
- The key uses the commit that `--base` resolves to, not the merge base, because `base_numbers/1` checks out `REF` itself.
- A bad cache entry falls back to measuring the base, and failures are never saved, so the cache can only change speed, not results.
- The saved entries live under `tmp/health-cache/`. The check keeps the 5 most recently used entries.
- File times have a resolution of one second. So each entry has an empty marker file whose name holds a use counter, and the counter gives the order of use.

## Why

- Issue [#1326](https://github.com/whyse-ab/ex-tales-forge/issues/1326): measuring the base took about 18.5 s of a run of about 27 s. A saved result skips that work on later runs with the same base commit.

## Alternatives rejected

- Rewriting the folder path in the copied compile manifest: about 17 s, but it depends on Mix internals.
- Per-file caching on the current side: it saves little.
- File modification times for the order of use: runs in the same second get the same time.

## Link to issue/PR

- Issue #1326
