# ex-tales-forge: agent map

North star: ETC, Easy To Change (`docs/principles.md`). These rules are for anyone, human or bot, who changes this repo.

## How changes land

1. Use a branch and a pull request. Never commit to `main`. Never push to `main`. Never force-push.
2. CI must be green. The required checks are **Test** and **Dialyzer**.
3. Fredrik merges. Only the security lanes may be merged by a bot (lock-only Hex bumps, and `security-fix` PRs outside Mon–Fri 08:00–18:00 Europe/Stockholm). Lane detail: `CONTRIBUTING.md`.
4. Fredrik's merge is the production deploy approval. Docs-only, tests-only and package changes get no automatic deploy. Detail: `CONTRIBUTING.md`.
5. Fly writes (secrets, scale, stop, delete) need Fredrik's own OK in chat. Deletes are a separate ask.
6. Secret names only, never values, in code, docs, commits, PRs, logs and chat.

Tales Forge is in hobby mode; Bobby works here only when Fredrik asks or an on-call alert fires.

Quality: before you open a PR, run `mix ci --fast` and the affected tests once. Use `mix test <files>` or `/workspace/bobby/bin/test.sh --changed` (the test files touched on the branch, plus the tests that mirror touched `lib/` files) for the affected tests. Do not open the PR until these checks are green. `mix ci --fast` runs the fast static checks. It skips the full test suite, the docs build, the docs link check and Dialyzer. GitHub CI runs the full `Test` and `Dialyzer` jobs once for each PR. That run is the safety net. For a docs-only PR, run `mix docs --warnings-as-errors` and `mix docs.check_links doc`. Run the full `mix ci` when you want the full CI suite on your machine. While working, run only the affected tests, even when many tests fail. After a CI failure or review rework, rerun only the affected tests plus `mix compile --warnings-as-errors`, and let GitHub CI run the full suite. UI copy and reports say "confidence", never "unsure" (`CONTRIBUTING.md`).

## Read next

`docs/vision.md` (the product), `docs/principles.md` (the rules for the code), `docs/decisions/` (one file for each decision; index in `docs/decisions/README.md`), `CONTRIBUTING.md` (how changes land in detail, writing rules).

## Code areas (decision 0012)

Start at the public module of the area. Other areas call only that module.

| Area | Folder | Public module | Holds |
|---|---|---|---|
| Characters | `lib/ex_tales_forge/characters/` | `TalesForge.Characters` | players and NPCs (one shape), creation, drafts, roster, Memory (`TalesForge.Characters.Memory`) |
| World | `lib/ex_tales_forge/world/` | `TalesForge.World` | places, locations and grids, positions, perception (`TalesForge.World.Perception`: what a character sees, so fog), prices, canon, fronts, scenes, adventures, world clock |
| Items | `lib/ex_tales_forge/items/` | none yet (`TalesForge.Items` comes with #854) | goods and item words today; catalogue and inventory later |
| Game | `lib/ex_tales_forge/game/` | `TalesForge.Game` | the turn engine: intent, rules (mechanics, combat, movement), trade, checks, sessions, turn records, the turn runner |
| AI | `lib/ex_tales_forge/ai/` | `TalesForge.AI.Jev` for Jev; `TalesForge.AI` does not exist | LLM client, AI call log and cost (`ai/calls`), Jev; prompts and GM reasoning still sit here but move to Turn (0017: AI only dispatches) |
| Accounts | `lib/ex_tales_forge/accounts/` | `TalesForge.Accounts` | sign-in (GitHub, X, reviewer code), players, waitlist and admission (`players`), the `/internal/*` bearer token, the old admin paths |
| Ops | `lib/ex_tales_forge/ops/` | `TalesForge.Ops` | tooling that is not the game: Playtest, Eval, Deploy, Admin, Maintenance |
| Web | `lib/ex_tales_forge_web/` | none | LiveViews, components, controllers, router |

Not in an area yet: the rest of `schemas/`, and the loose top-level files (`presence`, `mailer`, and so on).

`mix areas.check` (CI) fails on a new call into another area's internals. Today's exceptions are in `.github/areas-allowlist.txt`.
To remove an exception, call the public module of the area and delete the line from the list. The list only shrinks.
