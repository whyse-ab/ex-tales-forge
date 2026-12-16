# A skill action rolls one time: the skill split is removed

- **Date:** 2026-12-16, Bobby, issue 935
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 935)

## Decision

- The flag `SKILL_SPLIT` is removed. It was off in prod, so the off path is the only path now: one skill action gets one roll.
- The skill-split prototype is deleted: `TalesForge.Game.Rules.SkillSplit`, the split levels and part rolls in `TalesForge.Game.Rules.Mechanics`, the "Skill split" prompt section, the Jev `split` question, the Elixir split count in the intent heuristic, the `parts` and `split` fields of the mechanical resolution, and the split line of the roll line.
- The split thresholds (`config :ex_tales_forge, :skill_split`) and `mix intent.eval --skill-split` are deleted.
- The rules files in `priv/` keep the off text (Multi-Actions in combat) without the flag markers. The GM rules text does not change.
- Old saves can be reset. A stored resolution with `parts` or `split` loads; the keys are not read.

## Why

- Fredrik, 2026-12-14: no feature flags. A feature that is off and unfinished is deleted. It is in git history if it comes back, as a command and not as a prompt rule.
- Fredrik, 2026-12-14: no parallel old and new paths. Tests are the safety net.
- One path is easier to read, to test and to change.

## Link

- Issue [#935](https://github.com/whyse-ab/ex-tales-forge/issues/935)
