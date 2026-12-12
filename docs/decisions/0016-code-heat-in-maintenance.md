# The code heat map is part of Ops.Maintenance

- **Date:** 2026-12-12
- **Status:** accepted
- **Follow-up to:** PR #879 (issue #876, Ops part 2)

## Decision

The code heat map (`CodeHeat`, its `Sampler` and its `Tracer`) belongs to a new Ops sub-area, Maintenance. Its modules are `TalesForge.Ops.Maintenance.CodeHeat*` in `lib/ex_tales_forge/ops/maintenance/`. The public module is `TalesForge.Ops.Maintenance` (`ops/maintenance/maintenance.ex`). `TalesForge.Ops.Deploy` keeps only the deploy lanes.

## Why

Fredrik decided this on 2026-12-12, in answer to the question in PR #879. With the heat map out of `Ops.Deploy`, `Ops.Deploy` no longer names Ecto code.
