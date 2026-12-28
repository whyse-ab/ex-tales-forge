# Conversations record the deployed commit

- **Date:** 2026-12-28, Bobby, issue 1334
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1334)
- **Builds on:** [0144, Off-game conversations in admin](0144-off-game-conversations-in-admin.md), [0146, Blind comparison of conversations](0146-blind-comparison-of-conversations.md)

## Decision

- Fredrik approved on 2026-12-28: each off-game admin conversation saves the deployed commit of the code that runs it when it starts, and admin shows that commit with a link to the commit on GitHub.
- The `conversations` table gets a nullable `git_sha` string column. There is no backfill.
- The commit comes from `TalesForge.Ops.git_sha/0`, which reads `GIT_SHA`. This is the same source that playtest runs use. When the commit is unknown, the value is nil.
- Single conversations (`Conversations.start/1`) and both conversations of a comparison round (`insert_conversation!/2`) store the commit on the conversation.
- The admin conversation page shows a "Commit" entry in the status list. It shows the first 7 characters as a link to `https://github.com/whyse-ab/ex-tales-forge/commit/<sha>`.
- The compare page shows the commit of each conversation only in the details that appear after the reviewer chooses (`round.status == "compared"`). Before the choice, the page shows nothing about the commit.
- A conversation with no recorded commit, including every conversation saved before this change, shows "unknown". The commit is not guessed from dates or deployments.
- The short form and the GitHub link use `RunMeta.short_sha/1` and `RunMeta.commit_url/1` through `TalesForge.Ops`. The code is not copied.
- Hobby mode: no flag and no second path.

## Why

- A commit is better than a PR, because one deployment can include several PRs.
- The reviewer can tell which code generated a conversation. A code change is then not mistaken for a character setup change when conversations are compared.
- The commit stays on each conversation, not on the round, so single conversations and both conversations of a round use the same field.
- The commit stays hidden during a blind comparison, so it cannot bias the reviewer.

## Alternatives rejected

- Record a PR number, or list the PRs in a deployment.
- Store the commit on the round.
- Backfill or infer the commit of existing conversations.

## Link to issue/PR

- Issue #1334
