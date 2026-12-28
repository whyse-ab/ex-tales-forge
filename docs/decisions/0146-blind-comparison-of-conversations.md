# Blind comparison and ranking of off-game conversations

- **Date:** 2026-12-28, Bobby, issue 1324
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1324)

## Decision

- Off-game training cycle (Fredrik, 2026-12-27): two characters start with different setups and converse while trying to reach their goals. We analyse the conversation and the setups, with a human in the loop, in tournament style.
- The goal is the conversation, not the outcome. The comparison and the automatic score judge only how human and engaging the conversation is; reaching a goal does not affect the score.
- We tune character setups and prompts, not a model.
- Conversations and quality control live in admin (Fredrik, 2026-12-27).
- A setup version varies a setup only by each character's goal and an optional direction text, stored apart from the adventure, so the adventure files stay as authored.
- The comparison is blind: the admin sees the lines only, and the setup versions, scores and costs are shown after the choice.
- The ranking is a simple count of wins, not Elo.
- The riskiest assumption is whether automatic scores agree with the admin, so every comparison records whether they agree, and admin shows the counts.
- The automatic judge is one LLM call per conversation that reads only the lines, recorded in `ai_calls` with purpose `conversation_judge` as a bot cost.
- Three PRs: (1) generating and reading conversations in admin, done in #1316; (2) blind comparison and ranking in admin, this issue; (3) proposing changes to the winning setups for Fredrik to approve.

## Why

- Issue [#1324](https://github.com/whyse-ab/ex-tales-forge/issues/1324) asks for the second slice: blind comparison, automatic scoring, agreement counts, and setup version ranking in admin.

## Alternatives rejected

- Elo or other rating formulas: a simple count of wins and comparisons is clearer and easier to inspect at this stage.
- Editing adventure files or full character data in admin: setup versions vary only goal and direction and stay apart from the authored adventure.
- Showing setup versions or scores before the choice: blind comparison avoids bias.

## Link to issue/PR

- Issue #1324
