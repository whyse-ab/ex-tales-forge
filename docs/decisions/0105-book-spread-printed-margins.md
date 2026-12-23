# Book spread: printed-book margins and one text column

- **Date:** 2026-12-23, Bobby, issue 1183
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1183)

## Decision

- From 64rem (laptop), each page of the open book has printed-book margins: the outer margin is 15% of the page (2.5rem to 4.5rem), the gutter at the fold is 10% (1.5rem to 3rem), the top is 3.25rem (52px) and the bottom is 3.75rem (60px).
- The page width `--ms-page` is 84ch, so the text column is about 56 characters of story text per line.
- The Story heading, the story text and the input bar share one text column. The input bar has the width of the story text.
- Below 64rem (phone), the inline padding is `clamp(0.75rem, 3vw, 1.5rem)`: 12px at 390px. The story and the input bar share it.

## Why

- A real hardcover spread has wide outer and top and bottom margins and a tighter gutter. Reading is calm.
- One text column gives the page one clean left edge.
- A phone has little width, so compact margins keep the story readable with no horizontal scroll.

## Alternatives rejected

- The same margins on a phone: they take too much of a 390px screen.
- A fixed px measure: the page shrinks on a 1024px laptop, and percent margins scale with it.
