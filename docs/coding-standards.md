---
title: Coding standards
updated: 2026-10-09
---

# Coding standards

**Principle (Fredrik):** humans may need to understand the code one day. Code written by people or by coding bots must explain itself, be typed and be tested, and CI enforces this so a PR that breaks it can't merge.

Applies to [ex-tales-forge](https://github.com/whyse-ab/ex-tales-forge). Tooling: [PR #43](https://github.com/whyse-ab/ex-tales-forge/pull/43).

## The rules

1. **`@moduledoc` on every module.** Say what the module is for and how it fits into the system (the turn pipeline, who calls it, what it owns). Use `@moduledoc false` only for real internals, such as a helper used by one module.
2. **`@doc` on every public function.** Say what it returns and when it fails, not how it works line by line. Mark internal functions that are public only for tests with `@doc false`. Add a doctest (`iex>` example) where an example says it faster than prose and the function is pure.
3. **`@spec` on every public function**, checked by **Dialyzer** (dialyxir). Give structs a `@type t`, and use `Struct.t()` in specs rather than `%Struct{}`.
4. **Credo strict** (`mix credo --strict`), no new issues.
   **Code health ratchet** (`mix health.check`, [docs/health/README.md](health/README.md)): no new or bigger xref cycles, no new `lib/ex_tales_forge` → `lib/ex_tales_forge_web` references, no new function over the Credo complexity/ABC limits, no score above its ceiling, no new function with 4+ parameters and no listed one that gains parameters. "Baseline" is the base commit, measured again in CI; nothing is committed, so PRs never conflict on it.
   **At most 3 parameters per function.** The gate counts each `def`/`defp` head's parameters from the AST (default arguments count) and skips `@impl` callbacks. 3 is fine: Phoenix and OTP callbacks take 3 (`handle_event/3`, `handle_call/3`). The 206 functions with 4+ on 2026-10-17 are the allow-list (`wide_functions`, measured at the base), which may only shrink; pass a struct instead of the extra parameters. The struct is a pipeline accumulator, like `Plug.Conn` or `Ecto.Changeset`: one struct goes through small pure reducer steps (struct → struct, or `{:ok, struct}`), each step adds the fields it computes, and the effects (Repo, PubSub, Oban, LLM calls) run at the edge. Example: `World.initial_state/8` → `/3` with `%World.Lookup{}` (#337). When the struct holds a step's input, the step can add what it derives to the same struct, and the helpers take the struct: `Events.from_turn/7` → `/1` with `%Events.Turn{}`, and `event/6` → `/3`, because every event happens at the turn's tick and where the player ends up.
   **The router is not a cycle; pages that use each other are.** The `all` xref cycles leave out `lib/ex_tales_forge_web/router.ex` (every LiveView links to it with `~p` and it names every LiveView: 65 cycles with it, 30 without, on the same code). Compile-connected cycles and domain → web references keep it. A LiveView may not reference another LiveView (`live_view_references`, empty today, may only stay empty); put shared pieces in a function component or a LiveComponent. The history marks the merge where counting changed ("counting changed" in `trend.svg`), so the drop is not read as refactoring.
   **The gate measures only code we write: `lib/`.** Never `deps/` or generated framework code; framework-dictated shapes are exempt (`@impl` callbacks, the `~p` edges into the router, application.ex starting the generated web children).
5. **Formatted** (`mix format --check-formatted`).
6. **ExDoc**: `mix docs` builds a browsable docs site from the above, and it must build without warnings.
   Each release also builds it (Docker builder stage) and serves it to admins only at `/admin/code-docs`, behind the same admin login as `/admin/costs`. Live in production and playtest since 2026-10-07 (PR #44). Locally, `mix docs -f html -o priv/code_docs` makes it show up there.
7. **Tests for every change.** A bug fix gets a test that fails without the fix. Coverage is tracked with `mix test --cover`, and CI fails below the threshold in `mix.exs`. Raise the threshold as coverage grows; never lower it to make a PR pass.
8. **CI enforces 1–7** (the Test and Dialyzer jobs). Both must be required checks on `main`, so a failing PR can't merge, and production deploys only after both pass.

The patterns behind these rules, each with the PR that showed it, are in [Refactoring lessons](refactoring.md).

## Existing code: backfill gradually

- The rules apply in full to new modules and to every function a PR touches.
- Older modules are backfilled module by module, starting with the core: the GM turn (`Game.TurnProcessor`, `Game.Context`, `Game.Prompts`), `LLM`, the Character/Person side (`Game.NpcReactions`, the NPC agents) and the world agents (`World`, `World.*`).
- **Every new public function** needs `@spec` and `@doc` (or `@doc false`), in every non-admin module: the health ratchet (`mix health.check`, `undocumented_functions`) fails on a public function that lacks either and is not on the base's list. The base's list is the legacy baseline; it is measured at the base, so nobody edits it and it can only shrink. `@impl` callbacks are skipped, and a `@moduledoc false` module needs no `@doc`.
- Once a module has `@doc` and `@spec` on every public function, also add it to the `Readability.Specs` file list in `.credo.exs` and to `test/ex_tales_forge/coding_standards_test.exs`, so the whole module stays covered.
- **Admin code gets lighter gates** (decision 2026-10-09 "A fast deploy lane for admin work", [#107](https://github.com/whyse-ab/ex-tales-forge/pull/107), merged): files on the `[admin]` list in `.github/deploy-lanes.txt` (surveys, costs, playtest admin pages, `/team`) need formatting and tests only. Credo skips them, and they are not on the `@spec`/`@doc` lists. Game and shared code keep every rule above. Game and shared code must never depend on admin modules (`mix deploy.check_boundaries` in CI).
- Dialyzer runs on the whole app. A warning we accept goes in `.dialyzer_ignore.exs` with a reason; the file is empty today.

## Commands

```bash
mix precommit       # everything CI runs: compile, format, Credo, tests + coverage, docs, Dialyzer
mix dialyzer        # first run builds the PLT in priv/plts (a few minutes)
mix test --cover    # coverage summary; HTML report in cover/
mix docs            # docs site in doc/index.html
```

## Status (2026-10-07)

- Dialyzer: 0 warnings. The first run found 22, all fixed. One was a real bug: full ISO timestamps were dropped when importing decisions.
- Coverage: 73.3% (threshold 72%).
- Backfilled: `LLM`, `Game.TurnProcessor`, `Game.Context`, `Game.Prompts`, `Game.NpcReactions`, `World`, `World.Agent`, `World.Extract`, `World.Prices`. Every module has a `@moduledoc`.
