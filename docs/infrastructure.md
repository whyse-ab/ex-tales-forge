---
title: Infrastructure assets
updated: 2026-12-05
---

# Infrastructure assets

Everything Tales Forge runs on, in one place. "Login held by" says who can get in today, not who is responsible for anything. Never write secret values here; only say where they are stored.

## Now

| Asset | What it's for | Status | Cost | Login held by | Secret stored in |
|---|---|---|---|---|---|
| Domain `tales-forge.ai` | Game and admin addresses | Exists | SEK 2,318.75/year (from Fredrik 2026-10-06); on the costs page as yearly and monthly share ÷ 12, converted at the configured USD→SEK rate | Fredrik | Shared vault (todo) |
| GitHub organization `whyse-ab` | Holds `ex-tales-forge`, `tales-forge-docs`, `text-forge`; founders in one team | Created as `whyse-ab` (Team plan); ex-tales-forge and tales-forge-docs moved 2026-10-06, text-forge still under `fpahlen` | Team plan (branch protection included) | Fredrik | — |
| Fly.io account and app `tales-forge` | Hosts the game and its admin, region `arn` (Stockholm) | Live at tales-forge.fly.dev (org personal, account fredrik@whyse.se); deployed from PR #15 branch | ~$6–7/month (shared-cpu-1x, 1 GB, always on; auto-stop caused failed cold starts) | Fredrik | Shared vault (todo) |
| Postgres on Fly | Sessions, decisions, comments | Self-run Fly Postgres `tales-forge-db` (arn), attached | ~$6/month (shared-cpu-1x, 1 GB; 256 MB stalled under load. Unsupported; managed ~$38/month later if needed) | Fredrik | Fly secret `DATABASE_URL` |
| Tigris bucket `tales-forge-prod-portraits` | Character portraits: one full-resolution 9:16 master per character (portrait and seal are crops), kept for a later image-to-video slice | Created 2026-12-03 on Fredrik's OK, private, attached to `tales-forge`. Secrets staged, so they take effect on the next deploy. No code uses it yet (portrait slice planned) | $0.02/GB-month, first 5 GB free, egress free | Fredrik | Fly secrets `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_ENDPOINT_URL_S3`, `AWS_REGION`, `BUCKET_NAME` on `tales-forge` |
| Resend | Sends sign-in links now, player mail later | Not created | Free at current volume | — | Fly secret `RESEND_API_KEY` |
| xAI API keys | AI game master | Production key live; separate playtest key live on `tales-forge-playtest` | Usage-based; the main per-session cost | Fredrik | Fly secret `XAI_API_KEY` (one per app) |
| Table `ai_calls` (each app's Postgres) | AI cost per LLM call: tokens, model, cost (micro-USD), latency, status, linked to game session and turn; feeds the playtest spending caps | Merged ([ex-tales-forge #19](https://github.com/whyse-ab/ex-tales-forge/pull/19)), created by the release migration on deploy; `capped` rows from the spending caps merged ([#20](https://github.com/whyse-ab/ex-tales-forge/pull/20)) | Free (existing Postgres) | — | — (no new secret; cost read from `XAI_API_KEY` responses) |
| Table `playtest_runs` (playtest Postgres) | One row per persona bot run: session (a bot session), persona, module, build, turn limit, turns played, status, stop reason, start and finish times, notes; game time and the persona bot's own calls, time, tokens and cost (kept apart from the game). Feeds the admin playtest report | Merged ([ex-tales-forge #23](https://github.com/whyse-ab/ex-tales-forge/pull/23)); time and persona columns merged ([ex-tales-forge #24](https://github.com/whyse-ab/ex-tales-forge/pull/24)), live since 2026-10-06; created by the release migration on deploy (also in production, where it stays empty) | Free (existing Postgres) | — | — (no secret; `PLAYTEST_RUNNER_ENABLED` turns runs on, playtest only) |
| Table `playtest_scores` (playtest Postgres) | Judge scores for a playtest run: run, judge model, rubric version, score and quoted evidence per scorecard criterion, overall, rationale. One row per scoring; the newest is shown in the admin report | Merged ([ex-tales-forge #24](https://github.com/whyse-ab/ex-tales-forge/pull/24)), live since 2026-10-06; created by the release migration on deploy (also in production, where it stays empty) | Free (existing Postgres); each scoring is one AI call, about $0.004–0.008 | — | — (no secret; scoring only runs when `PLAYTEST_RUNNER_ENABLED` is on) |
| Other hosting-related costs | Misc hosting outside the Fly machines (DNS, registrar extras and similar) | Exists | SEK 400/year (from Fredrik 2026-10-06); on the costs page as yearly and monthly share ÷ 12 | Fredrik | — |
| TypeSafe Jev (persona-affect scoring) | Numeric frustrated→delighted scores for playtest runs (session + per turn); Hex `jev`, model `jev-1.13.0` | In review (ex-tales-forge branch `jev-persona-affect`). Key on playtest only | Usage-based at TypeSafe (~$0.042/1M input); mirrored into `ai_calls` as `scorer` | Fredrik | Fly secret `TYPESAFE_API_KEY` on `tales-forge-playtest` (set 2026-10-07; not on prod) |
| TypeSafe Jev (player intent and creation read) | One Jev call on the named `:intent` endpoint for play intent (`TalesForge.IntentJev`) and for people, class and origin during character creation (`creation_read`). Hex `jev`, model `jev-1.13.0`. Play falls back to the Elixir heuristic on error. | Live on production (the intent key was replaced 2026-12-04, after which a probe post returned 200). Also set on playtest, with its own key | Usage-based at TypeSafe (~$0.042/1M input); mirrored into `ai_calls` as call type `jev` | Fredrik | Fly secret `TYPESAFE_INTENT_API_KEY` (one key per Fly app). Config, not secrets: `INTENT_JEV` (`on`, `shadow` or `off`; default `on`) and `INTENT_JEV_TIMEOUT_MS` (default 1500). Names only; see [fly-secrets.md](fly-secrets.md) |
| Admin costs page `/admin/costs` | Read-only page for admins: AI spend per environment (production and playtest on one page) for today and this month on Stockholm time, split into game, persona and scorer with call and capped/error counts; average game cost per game session; a month-end AI projection; fixed costs (USD/month or SEK/year); USD with SEK at a fixed dated rate; a warning when playtest's fixed costs plus projected AI go over $15/month. Fixed costs, the rate and the threshold are edited in **one place**: `config :ex_tales_forge, TalesForge.Costs` in `config/config.exs` (ex-tales-forge) | Live since 2026-10-06 ([ex-tales-forge #28](https://github.com/whyse-ab/ex-tales-forge/pull/28)). Works without the peer (that section then says "not configured" or "unavailable") | Free (existing app) | — | — (no secret of its own; reads the peer with `COSTS_PEER_TOKEN`) |
| Endpoint `GET /internal/costs` (both apps) | Gives the other app's costs page this app's aggregated AI spend as JSON: totals per bucket and time window only, no rows, prompts or player data. Production fetches playtest's from `COSTS_PEER_URL` (3 s timeout) | Live since 2026-10-06 ([ex-tales-forge #28](https://github.com/whyse-ab/ex-tales-forge/pull/28)). On (`COSTS_PEER_TOKEN` set on both apps); a wrong token gets 401, and it is off (404) whenever the token is unset | Free | — | Fly secret `COSTS_PEER_TOKEN` (same value on both apps, set 2026-10-06); `COSTS_PEER_URL` is config, not a secret |
| GitHub docs token | Lets the admin import from `tales-forge-docs` and check `whyse-ab/tales-forge` team membership | Live (fine-grained, contents read + Members read) | Free | Fredrik | Fly secret `GITHUB_DOCS_TOKEN` |
| GitHub OAuth app *Tales Forge Admin* | "Sign in with GitHub", the only login (every page, from PR #54) | Live since v13 (2026-10-06), registered under `whyse-ab` | Free | Fredrik | Fly secrets `GITHUB_OAUTH_CLIENT_ID`, `GITHUB_OAUTH_CLIENT_SECRET` |
| X developer app *Tales Forge* | "Sign in with X" for players (OAuth 2.0 with PKCE, Web App type, scopes `tweet.read users.read`, no email). Callbacks: `https://tales-forge.ai/auth/x/callback`, `https://tales-forge.fly.dev/auth/x/callback` and `http://127.0.0.1:4000/auth/x/callback`. Setup: [x-sign-in.md](x-sign-in.md) | Created by Fredrik on 2026-12-05 | Free | Fredrik | 1Password vault `tales-forge`, item `Tales Forge X OAuth` (field `username` = client id, field `credential` = secret); Fly secrets `X_OAUTH_CLIENT_ID` and `X_OAUTH_CLIENT_SECRET` on `tales-forge`, set 2026-12-05 16:21 Europe/Stockholm |
| Reviewer access code | One shared code for reviewers without X or GitHub. On while the code is set and today is on or before `REVIEWER_UNTIL` | Off (not set) | Free | Fredrik | 1Password item `Tales Forge reviewer access`; Fly secret `REVIEWER_ACCESS_CODE`; `REVIEWER_UNTIL` is a plain `[env]` value in `fly.toml` |
| GitHub Actions CI and prod deploy | Tests every PR; deploys `main` to `tales-forge` after the tests pass ([environments](environments.md)). `main` is protected: required checks `Test` and `Dialyzer`; the production deploy runs only after both pass | Live (`.github/workflows/ci.yml`, merged in PR #16) | Free (public repo) | Fredrik | `FLY_API_TOKEN` (deploy token for `tales-forge`), an environment secret on `production` and `production-security` |
| Fly app `tales-forge-playtest` | Long-lived playtest (hobby mode: no longer deployed automatically; `.github/workflows/playtest.yml` is started only by hand) | **Stopped** on 2026-12-02 (scaled to 0). The app, config and image are kept; a redeploy brings it back. See [Board and playtest stops](#board-and-playtest-stops) | ~$0 while stopped (was ~$3.84/month) | Fredrik | Fly secrets on `tales-forge-playtest` (`DATABASE_URL`, `SECRET_KEY_BASE`, `ADMIN_EMAILS`, `ADMIN_GITHUB_TEAM`, `XAI_API_KEY`, `GITHUB_OAUTH_CLIENT_ID`, `GITHUB_OAUTH_CLIENT_SECRET`, `GITHUB_DOCS_TOKEN`); Actions secret `FLY_API_TOKEN_PLAYTEST` (set) |
| Postgres `tales-forge-playtest-db` | Playtest database; later also holds one database per PR preview | **Stopped** on 2026-12-02: machine `d8d1116b5d1918` stopped, volume `vol_rkgqq5mgolg3ody4` kept. See [Board and playtest stops](#board-and-playtest-stops) | Volume only, ~$0.15/month (machine was ~$3.84) | Fredrik | Fly secret `DATABASE_URL` on `tales-forge-playtest`; superuser password not stored |
| Fly PR preview apps `tales-forge-pr-<n>` | One throwaway app per open PR, with its own database on `tales-forge-playtest-db`, no AI key, destroyed on close | Decided, not built | ~$1.50/month est. | — | Generated per app; Actions secret for a Fly app-creating token (not created) |
| Google Drive folder | Shared docs and persona form until migrated here | Exists ([folder](https://drive.google.com/drive/folders/1tlNoL8WZJPgbFQVT4SipKi9odGnQM_PB)) | Free | Fredrik | — |
| Shared password vault | Logins and secrets not stuck in one head | Not chosen | Depends on tool | — | — |


## Board and playtest stops

Fredrik's decisions that day. Nothing listed here was deleted. Secret values are not written here.

### Tales Forge board app (`whyse-flow-tales-forge-prod`)

Machine `8901edf6d5e1e8` was stopped at 16:08 Europe/Stockholm, then given
`autostart=false`, so a visit does not start it again (Fredrik: "Back up the
Tales Forge board data and stop the whyse-flow-tales-forge-prod app. No
database change," then "Yes, turn off auto-start"). The shared Postgres
`whyse-workflow-db` was not altered; other Workflow tenants were not touched.

To bring the app back (does not delete anything):

```sh
env -u FLY_API_TOKEN -u FLY_ACCESS_TOKEN ~/.fly/bin/flyctl machine update 8901edf6d5e1e8 -a whyse-flow-tales-forge-prod --autostart=true
env -u FLY_API_TOKEN -u FLY_ACCESS_TOKEN ~/.fly/bin/flyctl machine start 8901edf6d5e1e8 -a whyse-flow-tales-forge-prod
```

The GitHub repository webhook **696608189** on `whyse-ab/ex-tales-forge`,
which posted to `https://whyse-flow-tales-forge-prod.fly.dev/webhooks/github`,
is inactive (`active=false`, not deleted). To turn it back on:

```sh
gh api -X PATCH repos/whyse-ab/ex-tales-forge/hooks/696608189 -F active=true
```

A full `pg_dump` of database `whyse_workflow` on `whyse-workflow-db`, taken
before the stop, is at `/workspace/bobby/backups/tf-board-2026-12-02.dump` on
the shared box and in `~/tales-forge-backups/` on Fredrik's Mac (4,759,331
bytes, sha256 prefix `7d01e6c6010635bb`).

### Playtest

The playtest app `tales-forge-playtest` was scaled to 0 on 2026-12-02 (Fredrik
OK'd this on 2026-11-23). Fly removes the machine when scaling to 0; the app,
its config and its image stay, so a redeploy brings it back. The playtest
database machine `d8d1116b5d1918` on `tales-forge-playtest-db` was stopped the
same day; volume `vol_rkgqq5mgolg3ody4` is kept. The dump, checked with
`pg_restore --list`, is at
`/workspace/bobby/backups/tales_forge_playtest-2026-12-02.dump` on the shared
box, with a copy in `~/tales-forge-backups/` on Fredrik's Mac.

Deleting the playtest app or database is a separate ask.

## Later

| Asset | What it's for | When |
|---|---|---|
| Self-play bots on playtest | Measure bot cost per session apart from real players, using the playtest app's own `XAI_API_KEY` (key exists) | When self-play starts (November) |
| Error and uptime monitoring (e.g. Sentry free tier plus an uptime check) | Know when the game breaks | Before outside players arrive |
| Stripe | Module purchases and prepaid credits | Before the first paying customer |

## To retire

| Asset | Why | When |
|---|---|---|
| Netlify site for tales-forge.ai | Old React app | When the Elixir rewrite replaces it |
| Supabase project | Old app's database and auth | Same time, after any data worth keeping is exported |

## Deploys

Playtest (`playtest.yml`, by hand) and production (`deploy-production.yml`, including calls from `deploy-lanes.yml`) both deploy through `.github/scripts/fly_deploy.sh`: `flyctl deploy --ha=false --wait-timeout 2m`. When Fly never starts a machine of the deploy (the release_command machine, or production's bluegreen green machine, stays in `created`), the script deploys the same pushed image once more (`flyctl deploy --image …`, no rebuild). A build failure, a long migration, a green machine that started but failed its health check, and any other error are not retried. CI runs shellcheck and `.github/scripts/fly_deploy_test.sh` (a fake flyctl, no Fly access) on every PR.

The GitHub environment `production` (repo Settings → Environments) requires `fpahlen` as reviewer, with `can_admins_bypass` false, so every production deploy in it waits for that approval. Bots must never approve production deployments: only Fredrik clicks Approve.

The GitHub environment `production-security` has no reviewer and allows only the branch `main`. `deploy-production.yml` uses it for the normal lane (Fredrik, 2026-12-02: "my merge is the approval"; on purpose, so a normal merge ships by itself after green CI) and for the security, security-fix and security-rollback lanes, on `main`, at all hours (Fredrik, 2026-11-23). Deploys started by hand and the admin lane keep the `production` environment and its reviewer gate. After a normal-lane deploy `deploy-lanes.yml` runs the production smoke check and rolls back to `deployed/production-previous` (lane `security-rollback`) if it fails. Both environments hold `FLY_API_TOKEN` as an environment secret; there is no repo-level `FLY_API_TOKEN`.

## GitHub sign-in for the admin

Since [ex-tales-forge PR #54](https://github.com/whyse-ab/ex-tales-forge/pull/54) ([decision 2026-10-07](decisions.md#2026-10-07-github-team-sign-in-is-the-only-login-on-production-and-playtest); in effect once merged and deployed), "Sign in with GitHub" is the only login, and every page (play and admin) needs it. Email magic links are gone. Each app has its own OAuth app, because a classic OAuth app has one callback URL: production uses *Tales Forge Admin* (below), and playtest a second app with callback `https://tales-forge-playtest.fly.dev/admin/auth/github/callback`.

OAuth app settings (GitHub → Settings → Developer settings → OAuth Apps → New OAuth App):

| Setting | Value |
|---|---|
| Application name | Tales Forge Admin |
| Homepage URL | https://tales-forge.fly.dev |
| Authorization callback URL | https://tales-forge.fly.dev/admin/auth/github/callback |
| Device flow | Off |
| Scopes | `read:org user:email` (requested by the app at sign-in; nothing to tick on the OAuth app) |

Who gets in: only active members of the `ADMIN_GITHUB_TEAM` team, `whyse-ab/tales-forge` (pending invites don't count), and every member gets the admin pages too. `ADMIN_EMAILS` no longer counts. Removing someone from the team ends their access within about 5 minutes. Unsetting `ADMIN_GITHUB_TEAM` locks everyone out at once. Nobody's GitHub token is stored. Signed out, only the front door `/` (static text and images, no database read, no AI call), the sign-in card (`/sign-in`, and `/admin/login` for the admin pages), the OAuth routes, the Fly health check `/health` and the machine-to-machine `GET /internal/costs` answer. Sign-out goes to `/`. `/internal/costs` needs the bearer token `COSTS_PEER_TOKEN` (401 with a wrong token, 404 while unset) and returns only aggregated spend totals per bucket and time window, no rows, prompts or player data. Everything else redirects to the sign-in card: `/admin/*` to `/admin/login`, the play pages to `/sign-in`.

Secrets (all required): `GITHUB_OAUTH_CLIENT_ID`, `GITHUB_OAUTH_CLIENT_SECRET`, `ADMIN_GITHUB_TEAM`. The team check also needs `GITHUB_DOCS_TOKEN` to read `whyse-ab` members (fine-grained token: organization permission *Members: read*; classic token: `read:org`).

## Fly secrets checklist

`DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_HOST`, `ADMIN_EMAILS`, `ADMIN_MAIL_FROM`, `MAIL_ADAPTER`, `RESEND_API_KEY` (or `POSTMARK_API_KEY`), `GITHUB_DOCS_TOKEN`, `XAI_API_KEY`; optional `GITHUB_OAUTH_CLIENT_ID`, `GITHUB_OAUTH_CLIENT_SECRET`, `ADMIN_GITHUB_TEAM`, `X_OAUTH_CLIENT_ID`, `X_OAUTH_CLIENT_SECRET` ("Sign in with X"; not set = the X button is hidden), `REVIEWER_ACCESS_CODE` (reviewer login; not set = off), `AI_CAP_SESSION_USD`, `AI_CAP_DAY_USD` (AI spending caps; in production, not set = $1 per session for X players and reviewers, and $10 per day for everyone including the team, from `config/runtime.exs`; team members are exempt from the $1 session cap, including sessions with no owner from before X sign-in; elsewhere not set = off. Production has `AI_CAP_DAY_USD` $10 since 2026-12-03), `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_ENDPOINT_URL_S3`, `AWS_REGION`, `BUCKET_NAME` (Tigris portraits bucket, set by `fly storage create`). Never set `PLAYTEST_RUNNER_ENABLED` in production; on playtest it turns on the persona bot runner. Steps are in `docs/DEPLOY-FLY.md` in ex-tales-forge.

Playtest (`tales-forge-playtest`) only needs `DATABASE_URL` and `SECRET_KEY_BASE` to boot. It has `ADMIN_EMAILS`, `ADMIN_GITHUB_TEAM`, its own `XAI_API_KEY` (spending caps `AI_CAP_SESSION_USD` $1.00 and `AI_CAP_DAY_USD` $10.00, set 2026-10-06), and GitHub sign-in (second OAuth app plus `GITHUB_DOCS_TOKEN`) too; `PHX_HOST` is in `fly.playtest.toml`. Per-secret status: [environments](environments.md#secrets-per-environment-names-only) and [fly-secrets](fly-secrets.md#playtest-tales-forge-playtest).
