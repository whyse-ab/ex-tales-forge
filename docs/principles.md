# Principles

## North star: ETC — Easy To Change
Good design is design that is easier to change than the alternative. Every decision, from a module name to a database table, is judged by one question: does this make the next change easier or harder? Code is read and changed far more often than it is written, by people and agents who do not remember why it is the way it is. Working code that is hard to change is a liability.

## What prevents ETC, and the principle against each

1. Duplicated knowledge → DRY — Don't Repeat Yourself.
   Every piece of knowledge has one authoritative place. DRY is about knowledge and intent, not about identical lines of code: two functions that look alike but mean different things may stay apart; one business rule written in two places must not. When a rule changes, you change it once.

2. Coupling → Orthogonality.
   Parts that do different jobs do not know about each other. A change in one place must not ripple into unrelated places. Signs of coupling: dependency cycles, modules that reach into another's internals, a function that needs eight arguments.

3. Hidden effects → Pure core, effects at the edges.
   Logic is plain data in, plain data out. Saving, sending, calling an API or an LLM happen at the edges, where they are easy to see, test and replace.

4. Irreversible decisions → Reversibility.
   No decision is final. Hide vendors, services and formats behind a small boundary so they can be swapped. New code replaces old code in the same PR, with tests as the safety net; no feature flags.

5. Decay → No broken windows.
   One tolerated mess invites the next. The code health ratchet makes today the worst the code may ever be: no metric may get worse, and every improvement becomes the new floor.
   Kaizen: every PR leaves the code we write a little better, counted as the Credo ABC complexity of the `lib/` files it touches (`mix health.check`).
   - Net: the touched files that already exist on main must together score at least one point lower than on main. A deleted file counts as all of its score taken away. A new file is left out of the net; it only has to keep to the per-function limits (complexity, ABC size, 4+ parameters), like all code.
   - One existing file may get slightly worse only when the same PR improves other code we write so the net still drops by at least one point, and the PR description says why that file got worse.
   - Hard cap: no file may score more than 10% above main, or 3 points above it when that is more (so a small file can still grow). Beyond that it must be split.
   - The ratchet applies only to code we write (`lib/`), never to deps, framework-dictated shapes, `@impl` callbacks or `~p` router edges. Docs- and config-only PRs touch no `lib/` file, so the net does not apply to them.

6. Guessing → Prove it.
   Tests show behaviour, health metrics show structure, real use shows value. Do not trust what you have not measured.

7. Clever over clear → Write for the reader.
   The next reader is a tired human or a fresh agent with no context. Plain names, small functions, structs over long argument lists. Prefer clear names and tests over `#` comments. Keep `@spec` on public functions. Use `@doc` for executable `iex>` doctests, not for prose. Keep `@moduledoc` to 1–3 lines. The untestable prose in `lib/` can only shrink (`mix health.check`, decision 0121).

## Practices in Tales Forge
- A turn is a pipeline of data transformations (Jev, premise check, mechanics, NPCs, prompt, GM, save), with side effects at the edges.
- The server decides, the GM narrates. Game facts (money, debts, deals, prices, position, who fled) are exact data; the GM never invents them.
- There is only GameCharacter. Every character has the same data, rules, memory and abilities. A Player Character is a GameCharacter whose intentions come from a human; an NPC is a GameCharacter whose intentions come from the system or the GM. Nothing else may differ: code never branches on player versus NPC except where intentions come in. Memories fade and are biased by each character's interests; game facts never are. Character code gets turn data passed in and never calls back into the turn processor.
- The domain never calls the web layer. The UI is built from components first; layouts and styles come after.
- There are no feature flags. New behaviour replaces old in the same PR; tests are the safety net.
- Times are stored in UTC and shown in the viewer's local time. A dependency is added only if it is actively maintained or held in high standing in the community.
- **Plain Ecto + Repo everywhere.** Don't add a second data layer without a decision.
- **Call-type rule** (`docs/call-types.md`): structured in + structured out = Elixir; unstructured in + structured out = Jev; prose = LLM. Use the LLM last, with the smallest input possible.
- **Intent before the GM.** One Jev call (`INTENT_JEV=on`), Elixir heuristic as fallback. The GM gets a typed `PlayerAction` plus a short quote. The raw message never goes to the GM.
- Important authored state stays human-readable in `priv/`.
- LLM replies use structured JSON with a strict schema.
- Turn history is auditable: every turn is a `Turn` row.
- Design, UX and plan docs live in docs/ on GitHub, never only on the bot box.
- Domain words live in [docs/vocabulary.md](vocabulary.md). New code uses those words.

## Testing practices
Tests are code too, and they have health. Test health is speed, clarity and signal. It is not DRYness or the `lib/` complexity scores. A little repetition is better than a clever test helper.

- Prefer fast in-process behaviour tests at the turn or LiveView boundary over unit tests of internal helper modules. Call real entry points such as `Talk.player/3` or `PlayLive` with stubbed LLM and Jev calls. Assert player-observable outcomes (`Chronicle` facts, `Present`, replies).
- Keep pure unit tests and `iex>` doctests for tricky pure rules, math or parsers. Good examples are coin math, `Mind` transitions and AST checks. Do not write isolated unit tests for every internal helper.
- Implement every player-level scenario in an issue's `## How to test` section at the real boundary. Do not weaken a scenario or replace it with an internal-helper test.
- Test observable behaviour, not private internals.
- In generic mechanic tests (trade, movement, vitality, trust, rules, LiveView), read adventure content ids from the loaded adventure or from the shared test helpers in `test/support/adventure_ids.ex`. This covers the player character, the start place, characters and items. Do not hardcode Tin Valley ids such as `"elara_hald"`, `"valley_inn"` or `"innkeep"`.
- Keep literal Tin Valley ids only in tests that verify Swords of Tin Valley content: adventure content checks, prompt fixtures, and Tin Valley acceptance scenarios.
- Start every new test file with `async: true`. Use `async: false` only when the test changes shared global state (`Application.put_env`, named processes, shared files). Then write the reason on the line above the `use` line: `# async: false - <reason>`.
- Do not use `Process.sleep` in tests. Synchronize with messages, `assert_receive` or LiveView events.
- `mix health.check` keeps the floor: a changed test file must not become `async: false` without a reason comment, and must not get more `Process.sleep` calls than at the base. CI shows the 10 slowest test modules in each log.
