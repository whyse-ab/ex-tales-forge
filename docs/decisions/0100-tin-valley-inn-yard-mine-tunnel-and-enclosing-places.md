# 0100, Plain-English Old mine tunnel, oiled-parts stash and enclosing places in PlotDepth

- **Date:** 2026-12-22, issue 1166
- **Status:** accepted (2026-12-22)
- **Decision:**
  - Rename the player-facing name of `old_adit` in Tin Valley from `Old adit` to `Old mine tunnel` (and `adit mouth` to `tunnel mouth`, `sluice pin` to `water-gate pin`), while keeping the internal place id `old_adit` so existing routes and replay fixtures stay intact.
  - Stock `Old mine tunnel` as an unpopulated dead drop with Aldo of Brennick's delay-not-destruction oiled-parts stash in a waxed cloth bundle (`water_gate_pin`, `wagon_pin`, `guild_tally_slip`) on a dry timber ledge, alongside the locked crate.
  - Deepen `Inn yard` with a live `miners_guild` front trigger on Aldo's wagon tampering and dusk slip-outs, plus forward-pull hooks on Old Rook and Wil Carrow.
  - Mark pure enclosing places (places that enclose other places in the world tree and hold no characters of their own) as `enclosing?: true` in `TalesForge.World.PlotDepth`, exclude them from the `shallow` count in `PlotDepth.summary/1`, and tag them as `enclosing` in `mix world.plot_depth`.
- **Why:** Players should meet plain English instead of mining jargon (`adit`, `sluice pin`). The oiled-parts stash explains the Miners' Guild's motive — delay the widows' wagons without wrecking the mine they plan to buy cheap on Day 30 — and ties `Old mine tunnel` back to `Mine workings`, `Brask's forge`, `Inn yard`, `Market Square`, and `Valley Inn`. Excluding pure enclosing places removes false `shallow` warnings for map hubs like `Tin Valley village` and `Tin Valley`.
- **Alternatives rejected:** Renaming the internal id `old_adit` (breaks routes and historical replay fixtures). Stationing a 17th character at `Old mine tunnel` (out of scope and spoils the quiet dead drop). Scoring physical items in `PlotDepth` (out of scope; `Old mine tunnel` staying `medium` is expected).
- **Link to issue/PR:** https://github.com/whyse-ab/ex-tales-forge/issues/1166
