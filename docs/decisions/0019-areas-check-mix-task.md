# The area boundary check is a mix task with a shrink-only allowlist

- **Date:** 2026-12-13, agreed by Fredrik
- **Status:** accepted
- **Builds on:** [0012, Code areas](0012-code-areas.md)

## Decision

- `mix areas.check` stops new calls from one code area into another area's internal modules. CI runs it in the Test job.
- The check is a custom mix task. It reads the references behind `mix xref graph`, as `mix deploy.check_boundaries` does.
- `.github/areas.txt` declares each area: its files, its public modules and its public data types.
- `.github/areas-allowlist.txt` holds today's violations, one `caller file -> internal module` pair per line.
- The check is a ratchet. A violation that is not in the list fails. A list entry that is no longer a violation fails, so the list only shrinks.
- CI compares the list with the base. The check fails when the list gained an entry. A new entry needs Fredrik's OK in the PR.

## Why

- Decision 0012 says that a CI check stops calls into another area's internal modules.
- A pair-level allowlist lets today's violations stay and stops each new caller. The check lands without a fix of old violations.
- The repo already has the graph reader and the task style in `mix deploy.check_boundaries`.

## Alternatives rejected

- The `boundary` library: it adds a dependency and a compiler. Its allowlist (`dirty_xrefs`) exempts a target module for every caller, not one caller and module pair. So a new caller of an exempted internal module passes.
- A big bang that fixes all violations before the check lands.

## Risks

- The task reads internal Mix API: `Mix.Compilers.Elixir.read_manifest/1` and its source and module records. An Elixir upgrade can break it. Then the check fails loudly, because every allowlist entry turns stale.

## Link to issue/PR

Issue 894.
