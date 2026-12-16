# A mood tag shows only when the moods differ

- **Date:** 2026-12-16, Bobby, issue 1016
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1016)

## Decision

- The Present list compares the mood tags of the people in the list now. When all of them have the same tag, no person gets the tag. When the tags differ, each person with a tag shows it.
- The comparison is in one view only. It does not compare a person with their earlier mood.
- The engine's reply in the story is plain prose, with no "Narrator" heading and no box.

## Why

- Issue 1016: "Now everyone is 'troubled', so the tag gives no information."
- A comparison in one view is the simplest rule that matches "only when they differ". It needs no history.

## Alternatives rejected

- Show a tag only when a person's mood changed from their earlier mood: it needs a stored history, and the first view shows no tags.
