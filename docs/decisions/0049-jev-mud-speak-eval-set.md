# A stored eval set of MUD-speak lines checks the live Jev pick

- **Date:** 2026-12-16, Bobby, issue 974
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 974)

## Decision

- The MUD-speak set is its own file and split: `test/fixtures/intent_eval/mud_speak/items.jsonl`, split `mud_speak`, in the row format of `test/fixtures/intent_eval/`. The gold is `gold.command`: the catalogue line as `Allowed.commands/3` writes it, or `"none"`. The shape is the `category`.
- `mix intent.eval` has one new reader, `chronicle`. It reads a row as `Chronicle.Talk.player/3` does: input that starts with `/` or `'` goes to the parser, other text goes to the same Jev pick (`Talk.Models`), with the catalogue of the row's scene. It does not run the LLM narration.
- The scene is the real Tin Valley start (`TalesForge.Ops.Eval.Scene`), with the row's people, inventory and open offer on top. The catalogue is the catalogue of the live game. There is no second catalogue builder.
- The reader posts through `Ops.Eval.JevCall`, so `--cache` and `--api-key` work as for the `jev` reader.
- The report gives the accuracy overall and for each shape, and the misses (id, shape, line, expected, got).
- A miss from playtest becomes a row with `source: "playtest"`. The tester posts it in the row format on issue [#975](https://github.com/whyse-ab/ex-tales-forge/issues/975) (`docs/testing/jev-mud-speak.md`).
- Gestures (`:nods`, `nods`, `waves`) expect `"none"` until `/emote` exists ([0045](0045-core-verb-list.md)). Change those rows when `/emote` ships.
- The set does not run in CI, because each run costs Jev calls.

## Why

- A line that the tester gets wrong is checked on every later change, not only once.
- Accuracy for each shape shows which shape is weak.
- The old `jev` reader measures the older intent read. Free text in play goes through `Chronicle.Talk`, so the set measures that.
- Fredrik, 2026-12-16: store tester findings as eval rows; use the shapes of Lynn Cherny's MOO research as patterns, not her logs.
- Case, 2026-12-16.
