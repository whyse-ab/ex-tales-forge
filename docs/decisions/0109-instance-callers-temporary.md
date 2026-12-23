# Game.Instance works on its caller's behalf and is temporary; CI tests run in parallel

- **Date:** 2026-12-23, Bobby, issue 1196
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1196)

## Decision

- `TalesForge.Game.Instance` gets the `$callers` of the process that starts it. Its load and its chronicle calls then use the caller's Ecto sandbox in tests.
- The instance is `restart: :temporary`, not `:transient`. A crashing instance does not restart. The next call starts it again.
- An `async: true` test stops only the instances it started (its pid is in their `$callers`).
- CI and `mix ci` run `mix test` without `--slowest-modules 10`. That flag sets `max_cases: 1`, so async tests did not run in parallel. This replaces that part of decision 0108.

## Why

- Without `$callers`, an instance started by an async test had no sandbox connection (`DBConnection.OwnershipError`). With `:transient`, its crashes restarted it until `World.Supervisor` and then the application supervisor (with `TalesForge.Repo`) went down.
- The async conversions of #1194 only pay off when the tests run in parallel.

## Alternatives rejected

- Shared sandbox mode for the tests that start instances: it makes them `async: false` again.
- Keep `--slowest-modules` in a separate CI step: a second full run costs too much.

## Link to issue/PR

- Issue #1196
