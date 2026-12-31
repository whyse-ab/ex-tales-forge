# 0160, mix ci runs static checks before affected tests

- **Date:** 2026-12-31
- **Decision:** Before a PR, run `mix ci --fast --changed`. This command runs the fast static checks and then the affected tests when the checks pass. GitHub CI runs the full test suite. `mix ci` is the single source of the check list. The `precommit` alias is removed. This updates the local command of decision 0134.
- **Why:** The check order now lives in code. Previously, the order lived in prose and drifted, which caused repeated full test runs.
- **Alternatives rejected:** Separate instructions for static checks and affected tests. Keeping the `precommit` alias as a second check list.
- **Link to issue/PR:** [Issue #1371](https://github.com/whyse-ab/ex-tales-forge/issues/1371)
