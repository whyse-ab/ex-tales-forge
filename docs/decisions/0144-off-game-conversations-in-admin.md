# Off-game conversations between two characters in admin

- **Date:** 2026-12-27, Bobby, issue 1316
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1316)

## Decision

- Off-game training cycle (Fredrik, 2026-12-27): two characters start with different setups (personality, goals, skills) and converse while trying to reach their goals. We analyse the conversation and the setups, with a human in the loop, in tournament style.
- The goal is the conversation, not the outcome. Goals only give the characters a reason to talk. Later ranking judges only how human and engaging the conversation is; reaching a goal does not affect the score.
- We tune character setups and prompts, not a model.
- Conversations and quality control live in admin (Fredrik, 2026-12-27): a Conversations page under Play and test.
- Three PRs: (1) generating and reading conversations in admin, this issue; (2) the tournament and Fredrik's ratings; (3) proposing changes to the winning setups for Fredrik to approve.
- Conversations are stored on their own, apart from player games, with setups, prompts and lines saved for the later slices.
- A conversation run goes in the background on its own task supervisor. It is not gated by the playtest runner switch, so it works from admin in production.
- The AI calls of a conversation have the purpose `conversation`, a bot cost like the playtest purposes, with the conversation id in `meta`.

## Why

- Issue [#1316](https://github.com/whyse-ab/ex-tales-forge/issues/1316) asks for the first slice: generating and reading conversations in admin.

## Link to issue/PR

- Issue #1316
