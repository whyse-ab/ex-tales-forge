# Skills and checks go back to d20

- **Date:** 2026-12-16, Bobby, issue 991
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 991)

## Decision

- Skills and skill checks use d20 again, with the roll-under d20 rules the game had just before the d100 switch (commit ea8156d9). Fredrik decided this on 2026-12-16: d100 was a compromise.
- This decision replaces the 2026-10-14 entry "Switch to D100 percentage system" in the archive `docs/decisions.md`.
- Checks: roll 1d20. The roll succeeds when it is equal to or under the effective skill. Natural 1 always succeeds (exceptional success). Natural 20 always fails, but for a raw skill of 15 or more it is a partial success. A roll above the skill and at most skill + 3 is a partial success. Any other roll fails. This is roll-under, not d20 + modifier against a difficulty number.
- Effective skill: a trained skill is its level plus the stat bonus ((stat − 10) div 2). An untrained skill (level 0) uses the untrained floor max(stat div 3, (stat − 10) div 2).
- Outcomes are `"success"`, `"partial_success"` and `"failure"`. The critical bands, the re-roll at 100, `"critical_success"` and `"critical_failure"` are gone. Natural 1 takes the place of a critical success where one gave an extra detail.
- A failure or a partial success banks 1 LP for the skill rolled.
- Growth: one improvement roll costs ceil(level / 3) LP. The 1d20 roll improves the skill by 1 when it is at least 11 and at least the level. Reflection is needed from level 10. A trainer adds +5. There is no 1d6+1 gain and no cap at 100.
- Combat: attack, counter and death rolls are d20. Parry = Dodge/2 + 10 + ((DEX − 10) div 2). Natural 1 is an exceptional hit. Natural 20 is a fumble. A death roll above CON/2 kills. Tactical modifiers are ±2.
- Detail levels: low 0–5, medium 6–11, high 12+, success margin 5.
- The one dice system is `"skill_d20"`. There is no second system and no feature flag.
- Creation: budget 25, cap 5, signature cap 7, class package 3/2/1, race fixed 3/2, human pool 5, half-elf pool 3, occupation core 2 and secondary 1. Seniority tiers are 4/8/12. Seed, NPC and persona skills are divided by 5.
- Saved data: one migration divides the saved skill levels in `characters.skills` (and in `characters.definition`) and in the session world state by 5, rounded down, and sets `game_system` to `"skill_d20"`. Old playtest data is kept. There is no conversion at read time.
- The character panel and the admin page show the level, not a percent. Roll lines and playtest reports say "d20".

## Why

- Tales Forge is Fredrik's hobby project now, and he wants d20 back.
- Every check is computed in Elixir, and the GM only narrates the result (decision [0025](0025-facts-first-prose-after.md)).
- Hobby mode: new code replaces old code in the same PR, and tests are the safety net.
- Issue [#991](https://github.com/whyse-ab/ex-tales-forge/issues/991).
