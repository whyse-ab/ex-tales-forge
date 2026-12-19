# 0085, The admin drops the Playtest runs and Code heat pages and keeps their backend

- **Date:** 2026-12-19, Fredrik, issue 1100
- **Status:** accepted (Fredrik 2026-12-19: "Dont use those")
- **Decision:**
  - The admin pages `/admin/play/runs`, `/admin/play/runs/:id` (with Character changes) and `/admin/operate/code-heat` go away. They answer 404.
  - The admin nav and the admin home do not link to them.
  - The backend stays: `TalesForge.Ops.Playtest.*`, `TalesForge.Ops.Maintenance.CodeHeat`, `mix code_heat.overhead`, `mix health.check.renames`, `Costs.PlaytestRuns` and the `playtest_runs` table. CI, the mix tasks and the Costs page use them.
- **Why:** Tales Forge is a hobby project now. Fredrik does not open these pages. Less UI code is easier to keep.
- **Alternatives rejected:**
  - Keep the pages.
  - Delete the backend too. CI, the mix tasks and the Costs page need it.
- **Link to issue/PR:** #1100
