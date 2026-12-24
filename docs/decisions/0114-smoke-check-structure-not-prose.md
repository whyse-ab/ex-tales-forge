# Smoke check: structure, not prose

- **Date:** 2026-12-24, Bobby, issue 1228
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1228)

## Decision

- Structure, not prose: smoke checks verify that the app boots, serves the front door, and lets visitors reach `/sign-in`. They never check specific marketing wording that Fredrik and Slick iterate on.
- Step 2 of `.github/scripts/smoke_check.py` (`GET / (front door)`) no longer looks for a pitch line. It passes when `GET /` answers HTTP 200, sends no redirect, and returns HTML with a `<title>` that contains `Tales Forge` and a link to `/sign-in`.
- The other smoke check steps (`/health`, `/admin`, `/sign-in`, websocket `phx_join`) stay unchanged.

## Why

- A check on literal marketing copy fails and rolls back a production deploy whenever the front-door copy changes, although the app works.
- Structural checks stay true across copy edits and still catch a front door that does not load, redirects, or loses the way to `/sign-in`.

## Alternatives rejected

- Updating the pitch line in the smoke check after every copy change: each missed update breaks a deploy.
- Removing the front-door step: loses the check that a signed-out visitor gets the front door.

## Link to issue/PR

- Issue #1228
