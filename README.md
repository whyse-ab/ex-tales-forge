# Tales Forge

**A fantasy world that keeps moving while you decide.**

Tales Forge is a role-playing game with an AI game master. You type what your character does, in your own words. Game code works out what you meant, checks it against the world (what you carry, who is nearby, where you stand), books the result, and only then lets the game master narrate it. The people in the world have personalities of their own, so a trade, a lie or a threat lands differently with an innkeeper than with a smith.

The game is early — a hobby project by Fredrik Pahlén at [Whyse AB](https://github.com/whyse-ab), Stockholm, and still changing. Play it at <https://tales-forge.fly.dev>. To play, sign in with X. New players may be placed on a waitlist.

## How it uses Grok

What the code does today (`config/config.exs`, `lib/ex_tales_forge/ops/config.ex`, `lib/ex_tales_forge/ai/llm.ex`):

- **The game master is xAI Grok.** `TalesForge.LLM.complete_turn/1` (from `TalesForge.Game.Gm`) narrates each turn and streams the text as it arrives. Character creation also calls Grok (`complete_creation_gm`, `complete_creation_fill`).
- **Default model: `grok-4.20-0309-non-reasoning`** (`TalesForge.Ops.Config.default_xai_model/0`). Set `XAI_MODEL` to change it. If you set a reasoning model, the code logs a warning and uses the default for turns (`TalesForge.LLM.effective_xai_model/0`), because reasoning models are too slow for live play. `TIER1_MODEL` and `TIER2_MODEL` can override the model per tier; when they are unset, both use this xAI model. Turn narration and character-creation calls use tier 2.
- **Portraits on the site were made with Grok Imagine.** They are static images (the front-door faces live under `priv/static/images/front-door/`). The running game does not call an image API.
- **Spend is tracked** per call in an `ai_calls` table. In production the caps default to $1 per tale and $10 per day (`AI_CAP_SESSION_USD`, `AI_CAP_DAY_USD`).
- **Without `XAI_API_KEY`** the game falls back to a mock narrator, so you can run it locally at no cost.

Reading what the player meant is done by **Jev**, a small model from TypeSafe (Hex package `jev`, model `jev-1.13.0`). It runs before the game master. The switch `INTENT_JEV` is on by default when unset (`TalesForge.IntentJev.Switch`). A read at or above 0.70 plays; a read below 0.45 may make the game ask a question (`INTENT_ACT_MIN_CONFIDENCE`, `INTENT_ASK_BELOW_CONFIDENCE`). The call's timeout is 1,500 ms by default (`INTENT_JEV_TIMEOUT_MS`). On a timeout, a missing key or an error, an Elixir reader takes over.

## One turn

```mermaid
flowchart LR
  P[Player line] --> J["Intent: TalesForge.IntentJev"]
  J --> Q["Oban job<br/>TalesForge.Workers.ProcessTurn"]
  Q --> TP["TurnProcessor.run/3"]
  TP --> A["Turn.Premise.check"]
  A --> B["Turn.Mechanics.apply"]
  B --> C["Turn.Reactions.react"]
  C --> D["Turn.Place.settle<br/>Turn.Notice.select"]
  D --> E["Turn.Prompt.build"]
  E --> F["Turn.Gm.narrate<br/>Grok, streamed"]
  F --> G["Turn.Outcome.persist"]
```

Every stage takes a `%Turn{}` and returns a `%Turn{}`. The core is plain data in and out; Jev, the Grok call and the save sit at the edges. See [docs/architecture.md](docs/architecture.md) and [docs/design-turn-pipeline.md](docs/design-turn-pipeline.md).

## Principles

Easy To Change (ETC) is the engineering north star: a pure core, with effects at the edges. The full list is in [docs/principles.md](docs/principles.md).

The stack is Elixir 1.18 on OTP 27, Phoenix 1.8 and LiveView 1.2, PostgreSQL, and Oban. One `TalesForge.Game.Instance` process runs per live game.

## Run it locally

Prerequisites: Elixir 1.18 / OTP 27 and a local PostgreSQL. `.mise.toml` pins Elixir `1.18.4-otp-27` and Postgres `18.6`.

```bash
git clone https://github.com/whyse-ab/ex-tales-forge.git && cd ex-tales-forge
cp .env.example .env        # then edit .env
mix setup                   # deps, database, assets
mix dev.check               # checks the database and the key
mix phx.server              # http://localhost:4000
```

The app loads `.env` in development (`config/runtime.exs`). You do not need to export the variables by hand.

Environment variable **names** (see `.env.example` and `config/runtime.exs`; never commit values):

- Game master: `XAI_API_KEY` (optional; without it you get the mock narrator), `XAI_MODEL`, `LLM_PROVIDER`
- Intent reading (optional): `TYPESAFE_INTENT_API_KEY`, `INTENT_JEV` (`on` / `off`)
- Database: `DATABASE_URL` (optional; the default is in `config/dev.exs`)
- Player sign-in: `X_OAUTH_CLIENT_ID`, `X_OAUTH_CLIENT_SECRET` (the X app callback is `/auth/x/callback`)
- Admin sign-in: `GITHUB_OAUTH_CLIENT_ID`, `GITHUB_OAUTH_CLIENT_SECRET`, `ADMIN_GITHUB_TEAM`, `GITHUB_DOCS_TOKEN`
- Spend caps (optional; production has defaults): `AI_CAP_SESSION_USD`, `AI_CAP_DAY_USD`

The front door is public at `/`. Playing locally needs Sign in with X configured.

Run `mix ci` once, right before opening the PR, not on each push. Do not open the PR until it is green. It runs the checks of the CI Test and Dialyzer jobs. While working, run only the affected tests with `/workspace/bobby/bin/test.sh --changed` (the test files touched on the branch, plus the tests that mirror touched `lib/` files) or `mix test <files>`, even when many tests fail. Rerun the full suite only after a code change that is meant to fix full-suite failures. After a CI failure or review rework, rerun only the affected tests plus `mix compile --warnings-as-errors`, and let GitHub CI run the full suite. CI stays the safety net for every push. `mix ci --fast` skips Dialyzer and the docs for quick loops.

## License

Tales Forge is free software under the [GNU Affero General Public License v3.0](LICENSE) (AGPL-3.0-only). If you run a modified copy as a network service, you must offer its source to the people who use it.

Copyright (C) 2026 Whyse AB.

Third-party data notices, including the wordfreq English frequencies (CC BY-SA 4.0) used for skill synonym sets, are in [NOTICE](NOTICE). See also [docs/credits.md](docs/credits.md).
