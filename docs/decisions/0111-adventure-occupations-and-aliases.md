# Adventure occupations and address aliases live in adventure data

- **Date:** 2026-12-23, Bobby, issue 1205
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1205)

## Decision

- Each adventure pack lists its occupations in `priv/adventures/<id>/occupations.json`. Each occupation has an id, `creation_aliases` (other words a player may use for it in character creation) and `address_aliases` (words that address a character of that occupation in speech).
- A character definition may hold an optional `aliases` list of titles or nicknames of that one character. The start books them on the character's `traits` fact, and books the adventure id on the `features` fact.
- `TalesForge.World.Adventures.Occupations` (through `TalesForge.World.occupations/1`) loads both, keyed by adventure. Character creation (`Read.Aliases`) and speech routing (`Commands.Epithet`) read it. The hardcoded occupation and epithet lists in those modules are removed.
- JSON over Markdown: structured lists that deterministic Elixir code reads live in JSON (`occupations.json`, like `character_defaults.json`), so Elixir never parses Markdown. `rules/*.md` stays human and GM prose.
- Adventure-scoped, not global: every adventure supplies its own `occupations.json`, so `lib/` stays genre-agnostic.
- Scope boundary: this covers occupations and character aliases only. Other genre words (races, classes, coins, fantasy item and place words) stay out of scope until we touch those areas or build a second genre.

## Why

- A future adventure in another genre (cyberpunk, gothic horror, sci-fi) can bring its own occupations without a change to engine code.
- One loader and one data file keep one clear path, with no parallel old and new lists.

## Alternatives rejected

- Markdown tables in `rules/`: Elixir would parse prose, which is fragile.
- A global occupations file in `priv/`: ties every adventure to one genre.
- Keeping the old lists as a fallback: leaves fantasy words in `lib/` and two paths to maintain.

## Link to issue/PR

- Issue #1205
