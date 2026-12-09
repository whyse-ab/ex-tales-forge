# Turn view diff

- **Date:** 2026-12-09 (defaults set by Bobby for #829 from the issue's recommendations; Fredrik can change them)
- **Decision:** The turn view (`/admin/play/sessions/:id/turns/:n`) compares each section with the same section of the previous turn as follows:
  1. **Line diff** for all sections, prose too (GM prompt, GM reply). Structured data is compared as pretty-printed JSON, one field per line.
  2. **One "Changes / Full" toggle for the whole page.** The default is Changes. The toggle is two links that set the query parameter `view` (`?view=full`), so it stays read-only, with no form and no event.
  3. **A section that the previous turn does not store** shows plain content with the note "previous turn has no stored data", not "everything added". Turn 1 shows plain content with the note "no previous turn".
- **Why:** Issue #829 recommends these three choices. A line diff is the simplest, and the GM prompt is already line-based. One toggle gives fewer controls. A note is more accurate than lines marked as added.
- **Alternatives rejected:** Word diff for prose. One toggle per section.
- **Link to issue/PR:** [#829](https://github.com/whyse-ab/ex-tales-forge/issues/829)
