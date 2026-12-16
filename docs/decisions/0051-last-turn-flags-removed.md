# The turn and the GM prompt have no flags

- **Date:** 2026-12-16, Bobby, issue 936
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 936)

## Decision

- The flag `SKILL_DETAIL_LEVEL` is removed. It was off in prod, so its code is deleted: the notice step (`TalesForge.Game.Notice` and `Notice.Detail`), `priv/rules/detail_levels.json`, the "Noticing" prompt section and the `profiles` adapter.
- The flag `TURN_OUTCOME_IN_PROMPT` is removed. It was off in prod, so the outcome record is not in the GM prompt. The record is still written as a `turn.outcome` event on each turn, and the playtest report still shows its lines.
- The flag `NPC_FIRST_MEETING` is removed. It was on in prod, so its behaviour stays: the GM prompt always marks each present NPC as first meeting or has met, and always has the first-meeting rule.
- The flag plumbing is removed: `flags` on `Turn.State` and `AI.Prompt.Ctx`, `read_flags/0`, `flag?/2`, the `:flags` option and the flag lists of the prompt profile. A section is in the profile or not.
- The stored gut reaction is removed: the game does not read or write `runtime["reaction"]` on a character row. The playtest character report still shows the reaction that an old run kept.
- `docs/principles.md` now says: "There are no feature flags. New behaviour replaces old in the same PR; tests are the safety net."
- Not changed: the real settings in `TalesForge.Ops.Config`, `HIERARCHICAL_LOCATIONS`, and the run conditions on a playtest run (`RunMeta.flags`: world features and models, which the admin pages show).

## Why

- Fredrik, 2026-12-14: no feature flags and no parallel old and new paths. Tests are the safety net.
- The live behaviour stays. The other path, and the code that only it used, is in git history if it comes back.

## Link

- Issue [#936](https://github.com/whyse-ab/ex-tales-forge/issues/936)
