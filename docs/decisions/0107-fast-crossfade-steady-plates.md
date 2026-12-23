# Fast crossfade and steady plates in the prologue

- **Date:** 2026-12-23, Bobby, issue 1182
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1182)

## Decision

- No slow reveals. Each prologue beat shows with a fast crossfade of about 220 ms.
- A click, Enter or Space shows the next beat at once, also during the crossfade.
- Steady plates. When consecutive beats share one artwork, the plate stays still. Only the text changes.
- The page has no boxed initial above beat 1. The first sentence starts the page.

## Why

- Returning players and fast readers move at their own pace. A fast crossfade keeps the page smooth and not abrupt.
- A still plate between beats prevents a distracting flash.
- The boxed initial repeated the first letter of beat 1.

## Alternatives rejected

- A sentence-by-sentence reveal at reading pace: it is slow for returning players.
- A fade of the plate on each beat: it flashes when the artwork does not change.

## Link to issue/PR

- Issue #1182
