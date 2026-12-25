# Hide recent 0-turn games and clear incomplete games older than 24 hours

- **Date:** 2026-12-25, Bobby, issue 1270
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1270)

## Decision

- `/admin/play/sessions` hides games with 0 turns whose `updated_at` is within the last 24 hours (UTC).
- Games with 0 turns that nobody changed for more than 24 hours show in the list. The **Clear incomplete (N)** button deletes them in one click.
- Games with at least 1 turn always show, and the button never deletes them.
- No background job deletes games. An admin clicks the button.

## Why

- A live tester who is mid-creation, or who comes back within a day, keeps the game. Nobody sees it in the admin list or deletes it by accident.
- Old games with 0 turns pile up. One click clears them.

## Alternatives rejected

- A scheduled cleanup job. It can delete a game that a tester still wants.
- A feature flag. The admin list changes directly.

## Link to issue/PR

- Issue #1270
