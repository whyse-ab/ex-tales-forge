# 0097, A read-only analyzer scores the plot plot depth of places

- **Date:** 2026-12-21, issue 1148
- **Status:** accepted (2026-12-21)
- **Decision:**
  - We build a read-only analyzer first: `TalesForge.World.PlotDepth` and `mix world.plot_depth`. Admin authoring comes later.
  - Plot depth is three signals over the adventure from `World.Pack.load/2`: active agendas (present characters with a concern), forward pull (hooks that name another place or character) and world pushback (live fronts with a trigger on the place). Hops from the starting place, dead ends and unreachable places come with them.
  - A small rule gives each place a band (`:deep`, `:medium`, `:shallow`). The limits are in one module attribute, so the rule is easy to read and to change. The report is information only; it is not a CI gate.
  - New names follow `docs/vocabulary.md` (`place`, `route`, `character`, `adventure`). Legacy keys from the pack change to these names at the boundary only.
- **Why:** Authors need to see where the story is shallow before they add content. A pure, rule-based report is cheap, easy to test and easy to change.
- **Alternatives rejected:** An `/admin` authoring page first (more work before we know the signals help). An LLM score (not transparent, not repeatable). Analysis of live play transcripts (later step).
- **Link to issue/PR:** https://github.com/whyse-ab/ex-tales-forge/issues/1148
