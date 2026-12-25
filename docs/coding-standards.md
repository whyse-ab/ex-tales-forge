---
title: Coding standards
updated: 2026-12-25
---

# Coding standards

**Principle (Fredrik):** humans may need to understand the code one day. Code written by people or by coding bots must explain itself, be typed and be tested, and CI enforces this so a PR that breaks it can't merge.

Applies to [ex-tales-forge](https://github.com/whyse-ab/ex-tales-forge). `mix precommit` runs every check. Credo (`.credo.exs`), the code health ratchet ([docs/health/README.md](health/README.md)), Dialyzer, ExDoc and the tests enforce the rules. This page keeps only what a check cannot decide.

## Judgment calls

1. **Keep a `@moduledoc` to 1–3 lines** that say what the module is for. Use `@moduledoc false` only for real internals, such as a helper used by one module. `mix health.check` counts `@moduledoc` lines beyond 3 as untestable prose.
2. **Use `@doc` for executable `iex>` doctests, not for prose.** A public function needs a `@spec`, not a `@doc`. `@doc false` is fine for an internal function. `mix health.check` counts the lines of a `@doc` block without an `iex>` doctest as untestable prose.
3. **Prefer clear names and tests over `#` comments.** `mix health.check` counts each `#` comment line as untestable prose.
4. **Untestable prose can only shrink.** In a `lib/` file that exists on the base, the untestable prose lines cannot grow. A new `lib/` file has 0 untestable prose lines (decision 0121).
5. **Give structs a `@type t`.** No check enforces this yet; most older structs lack it.
6. **Keep functions to 3 parameters.** When a function needs more, pass a struct. The struct is a pipeline accumulator, like `Plug.Conn` or `Ecto.Changeset`: it goes through small pure reducer steps (struct → struct, or `{:ok, struct}`), each step adds the fields it computes, and the effects (Repo, PubSub, Oban, LLM calls) run at the edge. Example: `World.initial_state/8` → `/3` with `%World.Lookup{}` (#337).
7. **A LiveView does not reference another LiveView.** Put shared pieces in a function component or a LiveComponent. The code health ratchet fails on a new reference.
8. **Every change has a test.** A bug fix gets a test that fails without the fix. Never lower the coverage threshold in `mix.exs` to make a PR pass.

The patterns behind these rules, each with the PR that showed it, are in [Refactoring lessons](refactoring.md).

## Existing code: backfill gradually

- The rules apply in full to new modules and to every function a PR touches. Older modules are backfilled one by one, core first: the GM turn, `LLM`, the character side and the world agents.
- Once a module has `@spec` on every public function, add it to the `Readability.Specs` file list in `.credo.exs` and to `test/ex_tales_forge/coding_standards_test.exs`, so the whole module stays covered.
- A Dialyzer warning we accept goes in `.dialyzer_ignore.exs` with a reason.
