# Self-check is always on, Jev reads catalogue v1, and the turn keeps the player's text

- **Date:** 2026-12-15, Bobby, issue 932
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 932)

## Decision

- The flags `JEV_SELF_CHECK`, `JEV_CATALOGUE_V2` and `HISTORY_STRIP_INJECTION` are removed. The behaviour that is live in prod stays. It is the only path now.
- Self-check is always on. Jev asks the self-check question right after the action. A turn that only asks about the player's own coins or pack gets its answer from the sheet and costs 0 ticks.
- Jev reads catalogue v1 only. The v2 catalogue is deleted: the actions `rest`, `work`, `equip`, `give` and `none_fits`, up to 3 ordered actions in one turn, the manner adverbs, skill list v2 and the work wage. They stay in git history.
- The turn does not strip out-of-character text. The turn plays it as any other turn and stores the player's text. Jev's history window still shows a placeholder for such a line, as before.
- The turn pipeline fixtures that wait for catalogue v2 stay pending.
- Old saves can be reset.

## Why

- Fredrik, 2026-12-14: no feature flags, and no parallel old and new paths. Tests are the safety net.
- Prod had `JEV_SELF_CHECK=on` (after Gentry's GO on playtest v425) and the other two flags off.
- One path is easier to read, to test and to change.
