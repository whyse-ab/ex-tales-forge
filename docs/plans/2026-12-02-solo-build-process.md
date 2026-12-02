# Plan: a solo build process (Fredrik and the WG bots)

Plan only. This file changes no code, workflows, Issues, webhooks or board
state. Fredrik decided on 2026-12-02 08:51 Stockholm that the Tales Forge
idea board and its card flow, the team chat posts, and founder approvals on
PRs all go away. The [whyse-ab/team](https://github.com/whyse-ab/team) repo
docs stay.

This revises `docs/hobby-mode.md` on bot roles: Case, Gentry and Slick come
back **on demand**. Bobby stays the builder and on-call devops. There are no
standing Tales Forge routines beyond what hobby mode already kept.

## Proposed flow

1. Fredrik asks Case.
2. Case writes a short GitHub Issue in `whyse-ab/ex-tales-forge`, with
   acceptance criteria.
3. Bobby builds a pull request from that Issue.
4. Case reviews the PR (process only: main still requires only **Test** and
   **Dialyzer**, and no approving review).
5. CI is green.
6. Fredrik merges, except for lanes that already auto-merge: the security
   and security-fix lanes, and the auto lane (docs-only and health-history),
   all in `.github/workflows/security-lane.yml`.
7. The existing deploy lanes run (`.github/workflows/deploy-lanes.yml`):
   admin, security and security-fix go straight to production through
   `production-security` (or the admin path in `deploy-production.yml`),
   then a production smoke check, then a rollback if that check fails.
   A normal (game) merge still waits for a start of
   `deploy-production.yml` and the `production` environment reviewer,
   unless Fredrik says otherwise below.

Gentry tests only when asked. Slick designs only when asked.

```mermaid
flowchart TD
  A[Fredrik asks Case] --> B[Case writes a short GitHub Issue]
  B --> C[Bobby opens a PR]
  C --> D[Case reviews]
  D --> E[Green CI]
  E --> F{Already an auto-merge lane?}
  F -->|security, security-fix, docs-only, health-history| G[Bot merges]
  F -->|everything else| H[Fredrik merges]
  G --> I[Existing deploy lanes]
  H --> I
  I --> J[Prod smoke, rollback on failure]
```

## What goes away (as found)

None of this is a GitHub required check on `ex-tales-forge`. Main requires
only Test and Dialyzer. There is no CI job, merge rule or branch-protection
review that demands a board card or a founder Approve on the PR.

The board and chat live in the Workflow app
([whyse-ab/workflow](https://github.com/whyse-ab/workflow)), on the Tales
Forge instance `whyse-flow-tales-forge-prod`. The product app only
redirects the old URLs there (`TalesForge.AppRole.workflow_paths/0`,
`TalesForgeWeb.WorkflowRedirectController`).

**Idea board and card flow**

- Pages: `/team` (the founders' page with the idea board and PR feed) and
  the board API under `/internal/board/*`
  (`WhyseFlowWeb.BoardApiController`: ideas, refinement, move, links,
  comments, PR attach). The product app redirects
  `https://tales-forge.fly.dev/team` and
  `https://tales-forge.fly.dev/internal/board/...` to
  `https://whyse-workflow.fly.dev` (or the TF instance).
- Card approvals and the Building "founder approved the PR" rule:
  `WhyseFlow.Board.Approve`, `WhyseFlow.Board.CardApprovals`,
  `WhyseFlow.Board.MergeApproval`. A merge on GitHub already counts as
  that founder's card approval.
- Bot wake-ups from card moves and GitHub events:
  `WhyseFlow.Board.GitHubEvents`, `WhyseFlow.Board.GitHubTriggers`,
  `WhyseFlow.Board.Workers.Notify`.
- The repository webhook on `whyse-ab/ex-tales-forge` that posts
  `pull_request`, `push` and `workflow_run` to
  `https://whyse-workflow.fly.dev/webhooks/github`
  (`docs/github-webhooks.md` in both repos). It updates the `/team` PR
  feed and the board. It is not a merge gate.
- Admin nav links on the product app: "Founders' page and PR feed" →
  `/team` (`lib/ex_tales_forge_web/admin_sections.ex`).

**Team chat posts**

- Bots read and write `GET`/`POST /internal/chat`
  (`WhyseFlowWeb.ChatApiController`, `WhyseFlow.Chat`). The product app
  redirects `https://tales-forge.fly.dev/internal/chat`.
- Mentions and thread messages can wake a bot
  (`chat.mention`, `chat.thread_message`).
- Case and Bobby Tales Forge status and board-wake routines in
  `whyse-ab/team` already stand paused. Those routine files stay; they
  are not deleted.

**Founder approvals on PRs**

- The board-card Approve button and the bots' old merge-list / "wait for
  a founder Approve on the card" process. That process is not enforced
  in GitHub Actions (already noted in `docs/hobby-mode.md`).
- `AGENTS.md` already says Fredrik merges, with the security lanes as
  the exception.

This does **not** by itself remove the GitHub environment reviewer on
`production` (fpahlen), which gates a normal or admin **deploy** in
`deploy-production.yml`. That is a deploy approval, not a PR approval.
See the open question below.

Do not delete Workflow product code. Other clients (Whyse, Babynord)
share [whyse-ab/workflow](https://github.com/whyse-ab/workflow).

## What replaces each

| Goes away | Replaced by |
|---|---|
| Idea board cards and refinement | GitHub Issues, with acceptance criteria in the body |
| Team chat status posts | The pull request description (and Issue comments) |
| Founder Approve on a board card, and merge lists | Fredrik's merge. Lanes that already auto-merge keep doing so |

## Migrating open board ideas

Reuse the already merged plan
[#623](https://github.com/whyse-ab/ex-tales-forge/pull/623)
(`docs/hobby-mode-issues-plan.md`). It has not been carried out yet.

Recount the board, export open ideas (and cards still in refining,
parked or check, plus the known bugs named there) to Issues with labels
`idea` or `bug`, then remove the board webhooks and archive the board
**read-only**. Do not delete the board app or its database. That remains
a separate ask, like hobby-mode step 8.

Merging this plan is the go to carry out #623.

## What stays

- Deploy lanes, including the package and git-ref guard: a security PR
  that adds or removes a package, or uses a git or other non-hex ref,
  still goes to Fredrik ([#615](https://github.com/whyse-ab/ex-tales-forge/pull/615),
  [#617](https://github.com/whyse-ab/ex-tales-forge/pull/617),
  [#618](https://github.com/whyse-ab/ex-tales-forge/pull/618),
  [#619](https://github.com/whyse-ab/ex-tales-forge/pull/619),
  [#624](https://github.com/whyse-ab/ex-tales-forge/pull/624)).
- Security audit, security lane, security-fix and security-rollback,
  with production smoke and rollback, through `production-security` at
  all hours. The signed `SECURITY_LANE_WEBHOOK_URL` note to Bobby stays
  (on-call, not team chat).
- Weekly encrypted prod backup (`.github/workflows/prod-backup.yml`,
  [#620](https://github.com/whyse-ab/ex-tales-forge/pull/620)).
- Uptime check on `https://tales-forge.fly.dev/health`
  (`.github/workflows/prod-uptime.yml`,
  [#621](https://github.com/whyse-ab/ex-tales-forge/pull/621)).
- Bobby's nightly team export.
- Docs still go through a PR, never straight to main.
- Fly writes still need Fredrik's own words. Deletes are a separate ask.
- The seven playtest-only flags stay off on production.

## Risks

- Auto-merging this plan itself: it is docs-only, so the auto lane would
  merge it once Test is green. Keep the PR a draft until Fredrik has
  read it; a draft cannot be merged.
- Archiving the board before the export would lose an easy mapping to
  Issues. Export first, then archive, as in #623.
- Removing the GitHub webhook stops the `/team` PR feed. That is
  intended once the board is archived. The feed is not a merge gate.
- A later cleanup must not strip board or chat code out of
  `whyse-ab/workflow`; only the Tales Forge instance is archived.
- `AGENTS.md` and `docs/hobby-mode.md` still say Bobby is the only bot.
  Until the follow-up docs PR, this plan is the working description.

## Build work for Bobby (in order)

Smallest first, deletion first, each step verifiable. Merging this plan
is the go for steps 1–3. Steps 4–5 are ordinary docs/cleanup PRs.

1. **Disable the GitHub webhook** on `whyse-ab/ex-tales-forge` that posts
   to `https://whyse-workflow.fly.dev/webhooks/github`. Not a code PR:
   turn the webhook off (or delete it) in repo settings. Check: no new
   deliveries; the board and `/team` PR feed stop updating.
2. **Export the open board ideas** to Issues, as in #623. Check: every
   exported card has an Issue URL; no duplicate of an already-open
   Issue.
3. **Archive the Tales Forge board** (`whyse-flow-tales-forge-prod`)
   read-only. Do not delete the app or its database, and do not change
   other Workflow tenants. Check: the board is readable and rejects
   writes; Whyse and Babynord boards are untouched.
4. **Docs PR:** update `AGENTS.md` "How changes land" (and a short note
   in `docs/hobby-mode.md`) so they match this flow: Case writes the
   Issue, Bobby builds, Case reviews, Fredrik merges or the existing
   auto lanes do. Check: the files describe this plan; no code change.
5. **Cleanup PR in `ex-tales-forge`:** drop or relabel the admin nav
   link to `/team` in `lib/ex_tales_forge_web/admin_sections.ex` once
   the board is archived. Leave the Workflow redirects in place so old
   bookmarks still reach the archive. Check: the admin home no longer
   presents the board as a live tool; `/team` still redirects.

## Open question

After Fredrik merges a **normal** (game) PR, should production still
wait for the `production` environment reviewer in
`deploy-production.yml`, as it does today? Or should that merge also
ship, the same way admin and security already do?
