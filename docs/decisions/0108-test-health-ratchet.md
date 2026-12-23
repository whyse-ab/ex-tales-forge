# Test health: rules in principles and a test/ ratchet in health.check

- **Date:** 2026-12-23, Bobby, issue 1193
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1193)

## Decision

- Tests are code too, and they have health. Test health is speed, clarity and behavioural signal. It is not DRYness or the `lib/` complexity scores.
- `docs/principles.md` lists the test rules. `mix health.check` enforces two of them as a ratchet against the base:
  - A changed test file that becomes `async: false` needs a `# async: false - <reason>` comment.
  - A test file cannot get more `Process.sleep` calls than at the base.
- `# async: false - <reason>` is the escape hatch for real global state (`Application.put_env`, named processes, shared files).
- CI runs `mix test --slowest-modules 10`, so each CI log shows the slow modules.

## Why

- Rules in prose alone drift. A ratchet keeps the floor and each fix lowers it.
- The base is the allow-list, so old test files stay as they are and no baseline file is committed.

## Alternatives rejected

- Credo ABC and Kaizen ratchets on `test/`: they reward clever helpers over clear tests.
- Hard wall-clock timeouts in CI: they make flaky failures.
- A converted suite in one PR: too large; the ratchet improves it step by step.

## Link to issue/PR

- Issue #1193
