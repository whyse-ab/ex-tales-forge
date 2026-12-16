# Places author their containers in the world data

- **Date:** 2026-12-16, Bobby, issue 997
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 997)
- **Builds on:** [0054, Items live in an object tree](0054-items-live-in-an-object-tree.md), [0053, Asking a trader's price opens a real offer](0053-price-question-opens-an-offer.md)

## Decision

- A place names its containers in its world file, `priv/adventures/<id>/world/<place>.md`, under the `containers` key:

  ```yaml
  containers:
    - bar counter
    - closed chest: torch
  ```

- One entry is `[closed ]<name>[: <item>, <item>]`. The container id is the name with `_` for each space (`bar counter` is `bar_counter`). `closed` books a `closed` fact. Each item is an item catalogue id, one of each, in the container.
- A new tale books the containers of every place that has them (`Start.Rooms.facts/1`). No place id is in Elixir code. A seller's `stock_in` names one of these containers.
- A seller owns its stock container. A person owns the containers it carries. `/pick up` takes nothing from a holder with an owner and gives a plain reason ("that is Brenna Holt's; ask Brenna Holt for it"). The `/pick up` chips leave those items out. Stock moves only through `/buy`, `/sell` and an accepted offer.
- `Facts.stock_holder/2` is the one stock holder: the stock container, or the seller when it has no stock container.

## Why

- The principle "Important authored state stays human-readable in `priv/`". The Valley Inn containers were written in Elixir.
- After #990 the bar counter was an open container, so `/pick up ale` took Brenna's stock for free. Decision 0053: goods move only through a real trade in game state.
- The pack frontmatter knows flat keys and lists of strings only. One short line for each container keeps the file readable without a new parser.
- Issue [#997](https://github.com/whyse-ab/ex-tales-forge/issues/997), review of PR #996.
