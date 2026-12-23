# Character view on the right page

- **Date:** 2026-12-23, Bobby, issue 1184
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1184)

## Decision

- A click on a character in Present, or on a known character in Bookmarks, opens the Character view on the right page of the book. It is not a modal. A "← Back to scene" link at the top shows the scene again.
- The Character view shows a large portrait and the name and role of a known character. A stranger gets a sketch silhouette ("?") and the appearance, with no name and no role.
- "What you know" shows only the memories of the player character (the starting memories and the earned memories from the chronicle) that name the character. A stranger gets no memories, so no memory shows a name that the player has not learned.
- The Character view never shows the psyche, the GM notes or hooks that the player has not found.
- A stranger label in Present has 6 words or fewer, with no leading article and no snake_case.

## Why

- A page of the book feels like a note page in the manuscript. A web popup does not.
- The memories come from the chronicle. They are safe for the player, and they change when the player learns more.
- Short labels fit the Present card with no "...".

## Alternatives rejected

- A modal: it hides the book and feels like a web page.
- A separate list of facts about each character: it is a second source of truth next to the memories.
