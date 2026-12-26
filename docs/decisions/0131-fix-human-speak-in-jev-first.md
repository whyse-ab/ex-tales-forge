# Fix human-speak misclassification in Jev first

- **Date:** 2026-12-26, Bobby, issue 1277
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1277)

## Decision

- Fix human-speak misclassification in Jev's slot prompt and menu first, backed by real playtest cases in `test/fixtures/intent_eval/mud_speak/items.jsonl`.
- Do not add runtime Elixir fallback guards for misfired `/give` or `/buy` commands until before/after `mix intent.eval` numbers show that Jev tuning alone is not enough.

## Why

- Real human playtest phrasing (bargaining figures, banter, companion introductions, and plain exits) is a classification task that Jev can learn directly from concise prompt wording and examples.
- Piling Elixir heuristics on top of Jev misses hides classification drift and creates extra code paths to maintain. Keeping the eval set and Jev prompt as the first line of defence keeps the engine small and measurable.

## Alternatives rejected

- Add runtime Elixir guards to intercept misfired `/give` or `/buy` clarifies before tuning Jev (held in #1275 pending eval results).

## Link to issue/PR

- Issue #1277
