# Turn diff shows hunks only

- **Date:** 2026-12-09 (Fredrik; context size from Case)
- **Decision:** In the turn view's Changes mode, each section hides unchanged text like `git diff`, especially in the GM prompt:
  1. A section shows only hunks: the changed lines and 3 lines of context before and after.
  2. Each run of hidden unchanged lines is one row, "… N unchanged lines", that opens in place (`<details>`, no form and no event).
  3. A section with no change is one line, for example "Prompt: unchanged".
  4. Full mode shows everything, as before.
  5. The context is 3 lines, git's default. Change it in one place: `@context` in `TalesForge.Ops.Admin.TurnDiff.Hunks`.
- **Why:** A long section such as the prompt is easier to read when it shows only what changed from the previous turn.
- **Alternatives rejected:** Word-level diff, syntax highlighting, and a context size that you choose in the UI (out of scope for #837).
- **Link to issue/PR:** [#837](https://github.com/whyse-ab/ex-tales-forge/issues/837)
