# The WebKit check runs only when the creation page may change

- **Date:** 2026-12-28, Bobby, issue 1336
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1336)

## Decision

- Fredrik agreed on 2026-12-28: run the optional WebKit check only when a change affects the character creation page or the shared layout, and fix the hidden failure at the same time.
- Pushes to main use the same path rule as pull requests. Otherwise most of the saving is lost, because every merge to main would still run WebKit.
- The `changes` job runs on pushes to main only to decide WebKit. Its `code` output is `true` there, so main keeps running every code check.
- When the changed files cannot be known for sure, WebKit runs.
- The path list is broad on purpose: creation logic, adventure content, sign-in plugs, configuration and dependencies are included, because a change there can change what the creation page shows.
- The prologue is passed with "Skip", which turns the page at once, instead of clicking "Next" once per beat.
- The "WebKit check (strict)" step uses `set -o pipefail`, so the step fails when `creation_check.py` fails or crashes. `tee` still writes `report.json`.
- The path decision lives in `.github/scripts/ci_changes.sh`. `.github/scripts/ci_changes_test.sh` tests it in the Test job.
- Deferred: caching Playwright and apt downloads (the earlier plan of this issue), and the official Playwright container image.

## Why

- The WebKit job installs Playwright and the WebKit system libraries on every run. Running it only when the creation page may have changed saves that time.
- Since 2026-12-20 the check stopped in the prologue, and the step still reported success, because the exit status of the pipeline was that of `tee`. With `pipefail`, a failed check fails the job.

## Link to issue/PR

- Issue #1336
