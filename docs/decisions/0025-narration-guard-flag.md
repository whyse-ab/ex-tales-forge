# The narration guard ships behind NARRATION_GUARD

- **Date:** 2026-12-14, from the Case review of PR 908 (issue 833)
- **Status:** proposed, for Fredrik's OK at merge
- **Builds on:** `docs/principles.md`: "Risky game behaviour ships behind a flag that stays off on prod until it passes on playtest."

## Decision

- The narration guard (`TalesForge.Turn.Checks.NarrationGuard`) runs only when the env var `NARRATION_GUARD` is `on` (also `true` or `1`). It is read with the other turn flags (`TalesForge.Ops.Config.narration_guard?/0`, `TalesForge.Turn.Run.read_flags/0`).
- The default is off. Prod keeps it off.
- Playtest turns it on first: `NARRATION_GUARD = "on"` in the `[env]` of `fly.playtest.toml`, or `fly secrets set NARRATION_GUARD=on -a tales-forge-playtest`. Fredrik makes this change.
- Prod gets the flag only after the guard passes on playtest, by Fredrik's decision.
- Tests turn the flag on in the test that needs it.

## Why

The guard replaces the whole GM reply when it finds a coin amount or a good that the server did not book. A false positive throws away a good reply. Playtest shows how often that happens before players see it.

## Alternatives rejected

- On by default: a false positive on prod costs a good reply, and nobody has measured the rate yet.
- A new flag system: `Ops.Config` env flags already do this job.

## Link to issue/PR

Issue 833, PR 908.
