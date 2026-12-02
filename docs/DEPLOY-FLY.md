# Deploy Tales Forge to Fly.io

App name placeholder: `tales-forge`. Primary region: `arn` (Stockholm).

## Prerequisites

- [Fly CLI](https://fly.io/docs/hands-on/install-flyctl/) installed
- This repo with `Dockerfile`, `fly.toml`, and `rel/overlays`

## 1. Login and launch

```bash
fly auth login
cd ex-tales-forge

# First time only — uses the committed fly.toml, does not deploy yet:
fly launch --no-deploy --copy-config --name tales-forge --region arn
# Or, if the app already exists:
# fly apps create tales-forge --org personal
```

## 2. Postgres

Pick one:

### Option A — Fly Managed Postgres (Basic, ~$38/mo)

Supported managed offering. Simpler ops.

```bash
fly mpg create --name tales-forge-db --region arn
fly mpg attach tales-forge-db -a tales-forge
```

(CLI names vary slightly by flyctl version; `fly postgres` / `fly mpg` — use current docs.)

### Option B — Self-run `fly postgres create` (cheaper, unsupported)

Classic unsupervised Postgres cluster. Cheaper, but **not** covered by Fly Managed support.

```bash
fly postgres create --name tales-forge-db --region arn --vm-size shared-cpu-1x --volume-size 10
fly postgres attach tales-forge-db -a tales-forge
```

Either option sets `DATABASE_URL` on the app.

## 3. Secrets

Generate a secret key base locally:

```bash
mix phx.gen.secret
```

Set every secret (never commit these):

```bash
fly secrets set \
  SECRET_KEY_BASE='<paste mix phx.gen.secret>' \
  PHX_HOST='tales-forge.fly.dev' \
  GITHUB_OAUTH_CLIENT_ID='...' \
  GITHUB_OAUTH_CLIENT_SECRET='...' \
  ADMIN_GITHUB_TEAM='whyse-ab/tales-forge' \
  GITHUB_DOCS_TOKEN='ghp_...' \
  XAI_API_KEY='xai-...' \
  -a tales-forge
```

| Secret | Purpose |
|--------|---------|
| `DATABASE_URL` | Set by `fly postgres attach` / Managed Postgres attach |
| `SECRET_KEY_BASE` | Cookie / session signing |
| `PHX_HOST` | Host for URL generation (update when adding a custom domain) |
| `GITHUB_OAUTH_CLIENT_ID` / `GITHUB_OAUTH_CLIENT_SECRET` | Required. GitHub OAuth app for "Sign in with GitHub", the only login (every page needs it). One OAuth app per host: callback `https://<PHX_HOST>/admin/auth/github/callback` (prod: `https://tales-forge.fly.dev/admin/auth/github/callback`), scopes `read:org user:email`. Without both nobody can sign in |
| `ADMIN_GITHUB_TEAM` | Required, `org/team-slug` (`whyse-ab/tales-forge`). Only active members of this team can sign in, and every member gets the admin pages too; unset = nobody can sign in |
| `GITHUB_DOCS_TOKEN` | Fine-grained or classic PAT with read access to `whyse-ab/ex-tales-forge` and to `whyse-ab` members (the team check for sign-in uses it) |
| `XAI_API_KEY` | Existing Grok LLM key for the game |

Optional: `TALES_FORGE_DOCS_PATH` is for local/dev sync only; production should use `GITHUB_DOCS_TOKEN`.

### Workflow secrets

The team tools (the idea board, the team chat, `/team`, the bots' API and the
GitHub webhook) are in the Workflow app, `whyse-ab/workflow`. Its secrets
(`BOARD_*`, `GITHUB_APP_*`, `GITHUB_WEBHOOK_SECRET`, `GITHUB_FEED_TOKEN`,
`GENTRY_QA_TOKEN`) are on the Fly app `whyse-workflow`, not here. See that repo's
`docs/cutover-runbook.md`.

This app keeps two tokens for the link to Workflow:

- `PRODUCT_APP_API_TOKEN`: Workflow sends it to read `GET /internal/product/*`.
- `WORKFLOW_API_TOKEN`: this app sends it to Workflow's
  `POST /internal/workflow/work-log/turns`. `WORKFLOW_URL` overrides the
  Workflow base URL (default https://whyse-workflow.fly.dev).

## 4. Deploy

Normally you don't run `fly deploy` by hand. A push to `main` that passes CI is classified by
`.github/workflows/deploy-lanes.yml` (hobby mode, `docs/hobby-mode.md` step 1).
Playtest is no longer deployed automatically (see [Playtest environment](#playtest-environment)).
Whether production follows automatically depends on the merge's **deploy lane** (ex-tales-forge
decision 2026-10-09 "A fast deploy lane for admin work" and 2026-10-11 "Security-bump lane"):

| Lane | When | Playtest | Production |
|------|------|----------|------------|
| **admin** | Every file the merge changed, and every file changed since the commit production runs, is on the `[admin]` list in `.github/deploy-lanes.txt` (surveys, costs, playtest admin pages, `/team`) | Manual only (`playtest.yml` by hand, while the machines are up) | Automatic, straight to production: no Gentry/batch gate, no prod OK |
| **security** | A merged PR that changes only `mix.lock` (and version pins in `mix.exs` deps) of existing Hex packages (major version bumps are allowed; adding or removing a package, or a git or other non-hex ref, is not this lane), has the label `security` or the title prefix `security:` and an advisory id (CVE, GHSA, EEF-CVE), with green CI; production would get nothing else | Manual only | Automatic, for exactly that sha, through `production-security` at all hours; smoke check on production, rollback on failure; Bobby tells the founders |
| **security-fix** | A high or critical advisory fix with the label `security-fix` (merged off-hours) | Manual only | Automatic after CI, at any hour, through `production-security`; `security-fix-deploy.yml` runs the guard, deploys, smokes production, and rolls back on failure |
| **normal** | Anything else: game engine code, shared code (sign-in, Repo and migrations, config, AICalls, `mix.exs`/deps, the router, CI), docs, a mixed merge, unknown files, or an unknown production commit | Manual only | Fredrik's merge is the approval (2026-12-02): automatic after green CI through `production-security` (on purpose), then a production smoke check and a rollback on failure. Package guard: no package added or removed, no git or other non-hex ref (major bumps of existing hex packages are fine), and some code to ship (not only docs, tests or Markdown), else a founder starts it by hand (`production` reviewer gate); an unknown production commit does the same |

`.github/workflows/deploy-lanes.yml` picks the lane after a green CI run on `main`
(`elixir .github/scripts/deploy_lane.exs`, logic in `TalesForge.DeployLanes`) and writes it,
with the files that decided it, to the run summary. "Since production" is measured against the
tag `deployed/production`, which every successful production deploy moves to its sha; without
that tag (before the first production deploy through the workflow) every merge is normal. So an
admin merge never carries an earlier game merge that still waits for a founder's Approve. To see
which lane a set of files would take:

```bash
elixir .github/scripts/deploy_lane.exs --files lib/ex_tales_forge_web/live/admin/costs_live.ex lib/ex_tales_forge_web/router.ex
elixir .github/scripts/deploy_lane.exs --sha <merge sha> --production <sha production runs>
```

The admin lane's production deploy is `.github/workflows/deploy-production.yml` called from
deploy-lanes.yml: the same "Verify commit" job, and inside the `deploy-prod` concurrency group it
deploys only if the sha is still the tip of main (the same tip guard) and production still
runs the commit the lane was picked against; otherwise it skips with a notice. CI's
"Admin boundary" step (`mix deploy.check_boundaries`) fails when game or shared code depends
on an `[admin]` file.

### Security lane

Decision 2026-10-11 "Security-bump lane". The rules are in `TalesForge.DeployLanes.Security`
(run with `elixir .github/scripts/security_lane.exs`); the unit tests use the fixtures in
`test/fixtures/security_lane/`.

1. **Find:** `.github/workflows/security-audit.yml` runs every hour (and by hand,
   `gh workflow run security-audit.yml`): `mix hex.audit` and `mix deps.audit` (mix_audit). For
   each package with an advisory it runs `mix deps.unlock <package>` then `mix deps.get`
   (neighbours too if the patched version is capped). When the update fixes the advisory, it
   opens a PR `security: <advisory id>: …` with the label `security`. A bump that adds or
   removes a package, or points at a git or other non-hex ref, goes to the founders. Otherwise
   the run summary names the package; a founder decides.
2. **Merge:** after the PR's CI run, `.github/workflows/security-lane.yml` checks the four rules
   (lock only, existing hex packages, advisory reference, Test and Dialyzer green) with the rules from
   `main`, and squash-merges the PR for exactly its head sha (`--match-head-commit`). When a rule
   fails, the summary shows PASS or FAIL for each rule and the PR takes the normal lane.
3. **Deploy:** the push to `main` runs CI, then deploy-lanes.yml. It checks the rules again on
   the merge, plus one more: everything since `deployed/production` is a lock bump of existing
   Hex packages (major bumps allowed) or an `[admin]` file. Then "Production (security lane)"
   starts deploy-production.yml with `lane=security`: the same "Verify commit" job and the same
   tip-of-main and production-unchanged guard as the admin lane. The deploy job always runs in
   the environment `production-security` (no reviewer, branch `main` only), at all hours, and
   only for a run on `main`. Normal and admin deploys keep the `production` environment and its
   reviewer gate. After the deploy, "Smoke check" tests production
   (`.github/scripts/smoke_check.py`: `/health`, the signed-out redirect, the sign-in page and a
   LiveView mount over the websocket; no game turn, because a turn calls the LLM). A failed
   smoke check rolls production back to `deployed/production-previous` (lane `security-rollback`).
   A `security-fix` merge is sent the same way: deploy-lanes.yml calls `security-fix-deploy.yml`,
   which re-checks the guard, deploys, smokes production, and rolls back on failure.
   Before `deployed/production` moves, its old value goes to the tag
   `deployed/production-previous`, the target of the `security-rollback` lane (also
   `production-security` at all hours on `main`; called from security-fix-deploy.yml when a
   production smoke check fails).
4. **Tell:** "Notify Bobby" posts a signed JSON note to `SECURITY_LANE_WEBHOOK_URL` (event
   `security_lane.deployed`: sha, PR, advisory ids, run URL). Bobby tells Gentry and the
   founders through Case. The headers are `X-Security-Lane-Timestamp`, and, with
   `SECURITY_LANE_WEBHOOK_KEY`, `Authorization: Bearer <key>` and
   `X-Security-Lane-Signature: sha256=<HMAC-SHA256 of "<timestamp>.<body>">` (the same scheme
   as the board webhooks).

GitHub Actions secrets for the lane (repo Settings → Secrets and variables → Actions):

| Secret | Needed for | Without it |
|--------|------------|------------|
| `SECURITY_BOT_APP_ID`, `SECURITY_BOT_APP_PRIVATE_KEY` | The bot that pushes the audit's branch, opens the PR and merges it. A GitHub App installed on `whyse-ab/ex-tales-forge` with *Contents: write*, *Pull requests: write* and *Issues: write* (the label). A PR or merge made with `GITHUB_TOKEN` does not start CI, so the bot must be an App or a PAT. In the `main` ruleset, add the App as a bypass actor, so it can merge without a review | Use `SECURITY_BOT_TOKEN` instead. With neither, the audit only reports and a qualifying PR waits for a founder's Approve |
| `SECURITY_BOT_TOKEN` | Optional fallback for the App: a fine-grained PAT, repository access only `whyse-ab/ex-tales-forge`, *Contents: write*, *Pull requests: write*, *Issues: write* | See above |
| `SECURITY_LANE_WEBHOOK_URL` | Optional: Bobby's webhook for the note after a security-lane deploy | No note; the run summary says so |
| `SECURITY_LANE_WEBHOOK_KEY` | Optional: the key for the bearer token and the HMAC signature | The note goes out unsigned |

### Auto lane (merge only)

[Design: auto-merge](https://github.com/whyse-ab/ex-tales-forge/blob/main/docs/design-auto-merge.md). A PR that does not change `mix.lock` is merged by the
bot (the `whyse-merge-bot` App, through the secrets above) when it is **docs-only** (every path
under `docs/`) or the **health-history** PR, nothing it changes is on `[founder]` in
`.github/deploy-lanes.txt`, it deletes nothing outside `docs/` and `test/`, it has no
`user-visible` label, and every check run and commit status on its head sha passed.
`.github/workflows/security-lane.yml` checks this after CI with the rules from `main`
(`TalesForge.DeployLanes.Auto`, `elixir .github/scripts/auto_lane.exs`) and merges with
`gh pr merge --squash --match-head-commit <sha>`. Everything else waits for a founder. The auto
lane only merges: the deploy that follows is the normal lane (Fredrik's merge is the approval; it ships by itself after green CI, the smoke check and a rollback on failure).

Dry runs, which never merge: `gh workflow run security-lane.yml -f pr=<number>` (merging needs
`-f dry_run=false`), or locally over merged PRs:
`elixir .github/scripts/auto_lane.exs history --prs prs.json`.

Normal lane: production is the manual GitHub Actions workflow
`.github/workflows/deploy-production.yml` ("Deploy to production"), started once Fredrik has
OK'd the build:

```bash
gh workflow run deploy-production.yml -R whyse-ab/ex-tales-forge -f sha=<full 40-character sha on main>
```

It first checks that the sha is on `main` and that its `Test` and `Dialyzer` checks passed
(and warns if no successful playtest deploy of it is found), then deploys exactly that commit
in the GitHub environment `production` (its required reviewer makes the job wait for
approval, for a deploy started by hand and in the admin lane; the normal, security,
security-fix and security-rollback lanes use `production-security`, which has no reviewer). It uses `FLY_API_TOKEN` (a deploy token scoped to
`tales-forge`, created with `fly tokens create deploy -a tales-forge`), an environment secret
on `production` and `production-security`. Deploys run one at a time
and are never cancelled mid-way. After a successful deploy it moves the tag
`deployed/production` to the sha.

Manual deploy, the fallback when Actions is down (same command the workflow runs):

```bash
fly deploy --remote-only --depot=false -a tales-forge --ha=false
```

`release_command` runs `/app/bin/migrate` (Ecto migrations) before the new machines take traffic.

The CI deploys (`playtest.yml` by hand, `deploy-production.yml`) run `flyctl deploy` through `.github/scripts/fly_deploy.sh`. It sets `--wait-timeout 2m`, and when the release machine never starts (it stays in `created` on Fly's side, as happened twice on 2026-10-17), it deploys the same pushed image once more. A migration that runs long is bounded by `--release-command-timeout` (5m) and is not retried.

Notes from the first deploy:

- If the Depot builder hangs at "Waiting for depot builder...", use Fly's own builder:
  `fly deploy --remote-only --depot=false -a tales-forge --ha=false`.
- The Docker image uses Elixir 1.18 (`mix.exs` requires `~> 1.18`).
- `mix compile` must run before `mix assets.deploy` (Phoenix 1.8 colocated hooks/CSS).
- `ECTO_IPV6=true` is set in `fly.toml` because `.flycast` / `.internal` addresses are IPv6-only.
- The HTTP health check hits `GET /health`, the only page that needs no sign-in (everything
  else redirects to `/admin/login`). It sends `X-Forwarded-Proto: https` so `force_ssl`
  doesn't 301 it.

## Playtest environment

A long-lived playtest copy of the game runs as Fly app `tales-forge-playtest`
(<https://tales-forge-playtest.fly.dev>, arn, shared-cpu-1x 512MB),
with its own Fly Postgres cluster `tales-forge-playtest-db` (postgres-flex, single node,
shared-cpu-1x 512MB, 1GB volume). On 2026-12-02 the playtest app was scaled to 0
and the database machine `d8d1116b5d1918` was stopped (volume
`vol_rkgqq5mgolg3ody4` kept). The dump is at
`/workspace/bobby/backups/tales_forge_playtest-2026-12-02.dump`. Details and how
to start them again: [infrastructure, Board and playtest stops](https://github.com/whyse-ab/ex-tales-forge/blob/main/docs/infrastructure.md#board-and-playtest-stops).
Config: `fly.playtest.toml` (same as `fly.toml`
apart from app name, `PHX_HOST`, memory and `swap_size_mb = 512`: at 512MB without swap the BEAM
is OOM-killed during boot).

Deploys: `.github/workflows/playtest.yml` is started only by hand (hobby mode; Actions →
"Deploy to playtest" → Run workflow, or `gh workflow run playtest.yml -f sha=<sha>`; no sha =
the tip of main). Admin and security merges go straight to production through
`deploy-lanes.yml` (see [Deploy](#4-deploy)); a normal merge ships by itself (the package guard and a smoke check with rollback, see the lane table); only a merge that adds or removes a package or uses a non-hex ref waits for a founder to start the deploy.
Right before deploying, the workflow fetches `origin/main` and deploys only if the commit is
still the tip of main; otherwise it skips with a notice and the run still succeeds. To deploy
an older commit on purpose, run it by hand with
`gh workflow run playtest.yml -f sha=<sha> -f force=true`. Playtest deploys run one at a time
and are never cancelled mid-way.
It uses the Actions secret `FLY_API_TOKEN_PLAYTEST`, a deploy token scoped to the playtest app
(`fly tokens create deploy -a tales-forge-playtest`). It is a separate workflow, so a failed
playtest deploy never fails the CI run.

Manual deploy:

```bash
fly deploy --remote-only --depot=false -c fly.playtest.toml -a tales-forge-playtest --ha=false
```

Secrets (own values, never copied from prod): `DATABASE_URL` (from `fly postgres attach`),
`SECRET_KEY_BASE`, `XAI_API_KEY`, and the sign-in set: its own GitHub OAuth app
(`GITHUB_OAUTH_CLIENT_ID` / `GITHUB_OAUTH_CLIENT_SECRET`, callback
`https://tales-forge-playtest.fly.dev/admin/auth/github/callback`), `ADMIN_GITHUB_TEAM` and
`GITHUB_DOCS_TOKEN` (same team and token as prod). Without `XAI_API_KEY` the game runs with
mock narration.

## 5. Seed decisions / docs

SSH into a machine (or use `fly machine exec`) and run the sync once the app is up:

```bash
fly ssh console -a tales-forge
# Inside the release:
/app/bin/ex_tales_forge eval 'TalesForge.Collab.sync_from_github(System.get_env("GITHUB_DOCS_TOKEN"))'
```

Or from a laptop with the token and a checkout:

```bash
GITHUB_DOCS_TOKEN=… mix tales.sync_docs --github
# against a local DB that you then dump — prefer the eval on Fly above.
```

In the UI: **Admin → Decisions → Sync from repo**.

## 6. Custom domain `admin.tales-forge.ai`

Not in use. `tales-forge.ai` stays on Netlify for now (ex-tales-forge
`docs/decisions.md`, 2026-10-06), no environment gets Fly certificates or DNS
changes, and deploys are checked on `tales-forge.fly.dev` and
`tales-forge-playtest.fly.dev`. Kept for when that decision changes:

```bash
fly certs add admin.tales-forge.ai -a tales-forge
# Add the DNS records Fly prints (A/AAAA or CNAME) at your DNS host.
fly secrets set PHX_HOST='admin.tales-forge.ai' -a tales-forge
# The GitHub OAuth app's callback must then be https://admin.tales-forge.ai/admin/auth/github/callback
fly deploy -a tales-forge
```

Point the public game hostname separately if you use another domain; admin and player share this app.

## Smoke check

1. Open `https://tales-forge.fly.dev/` signed out: it must redirect to `/admin/login`
2. `curl -i https://tales-forge.fly.dev/health` answers `200 ok`
3. "Sign in with GitHub" as a `whyse-ab/tales-forge` team member → back in the app
4. Admin → Decision queue → Sync from repo
