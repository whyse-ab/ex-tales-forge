# Drop the @doc requirement and ratchet down untestable prose

- **Date:** 2026-12-25, Bobby, issue 1252
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1252)

## Decision

- A public function needs a `@spec`. It does not need a `@doc`.
- Use `@doc` for executable `iex>` doctests, not for prose.
- Keep `@moduledoc` to 1–3 lines. Credo's `ModuleDoc` check stays on.
- Prefer clear names and tests over `#` comments.
- `mix health.check` counts the untestable prose lines of each `.ex` file under `lib/`:
  - `@moduledoc` content lines beyond 3 (`@moduledoc false` counts as 0);
  - the lines of `@doc` blocks without an `iex>` doctest (`@doc false` counts as 0);
  - `#` comment lines.
- The ratchet: an existing `lib/` file cannot have more untestable prose lines than at the base commit. A new `lib/` file has 0.

## Baseline

Measured on `main` at `b776620`: 496 files, 76,720 lines, 2,715.7 KB in `lib/`.

- All comments and docs: 16,784 lines (21.9%), 842.3 KB (31.0% of bytes).
- `@moduledoc`: 7,948 lines, 392.2 KB. 653 of 706 blocks have more than one line.
- `@doc`: 7,131 lines, 340.7 KB, 1,970 blocks. 217 blocks (11%) have an `iex>` doctest, so 89% have none.
- `#` comments: 1,705 lines, 109.5 KB.

## Why

- Untestable prose takes 31.0% of the bytes in `lib/`. Bobby's context window serves executable code, types and tests better.
- A 1–3 line `@moduledoc` lets Bobby see what a module owns without reading the file.
- Doctests are executable tests, so they earn their place.
- The base is the ceiling for each file, so old files stay as they are and each trim lowers the ceiling.

## Alternatives rejected

- A repo-wide sweep that deletes comments and `@doc` blocks in one PR: too large. The ratchet shrinks them step by step.
- Disabling Credo's `ModuleDoc` check: a short `@moduledoc` saves context.

## Link to issue/PR

- Issue #1252
