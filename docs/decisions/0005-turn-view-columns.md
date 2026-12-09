# Turn view columns

- **Date:** 2026-12-09 (default set by Bobby for #812; Fredrik can change it)
- **Decision:** The read-only turn view (`/admin/play/sessions/:id/turns/:n`) has three columns at 1440 px and wider, and stacks them below that. Column 1, Input: player text, Jev read, roll and mechanical resolution. Column 2, World: what moved, rules fired, NPC purses, place and characters present. Column 3, GM: full GM prompt with the "Copy full prompt" control, and GM reply.
- **Why:** Issue #812 leaves open which content goes in which column. This default follows the order of a turn: what came in, what the world did, what the GM got and replied.
- **Alternatives rejected:** None yet. The column order is an open question for Fredrik.
- **Link to issue/PR:** [#812](https://github.com/whyse-ab/ex-tales-forge/issues/812)
