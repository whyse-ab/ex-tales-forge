# CHA matters: first-impression trust, trust drift, and trust-driven prices

- **Date:** 2026-12-25, Bobby, issue 1174
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1174)

## Decision

Route Charisma (CHA) through character trust (`-1.0..1.0`) so CHA shapes everyday talk and trade without hard blocks or extra LLM calls:

- **Three CHA bands (`TalesForge.Characters.Charisma`):** low (`<= 8`), average (`9..13`), and high (`>= 14`).
- **First-impression starting trust (`TalesForge.Characters.Memory.Relationships`):** when no relationship fact exists yet between a character and the player, initial trust starts at `-0.25` (low CHA), `0.0` (average CHA), or `+0.25` (high CHA). Unmet characters stay marked as first meeting.
- **Trust drift scaling (`TalesForge.Characters.Mind`):** low CHA scales negative trust shifts by `1.25x` and positive shifts by `0.75x`; average CHA uses `1.0x` both ways; high CHA scales negative shifts by `0.75x` and positive shifts by `1.25x`. Trust stays clamped to `-1.0..1.0`.
- **Dynamic per-turn first-impression cue:** one plain-English cue from CHA appears in the dynamic per-turn prompt on both `CharacterVoice` talk turns (in the Mind tail) and `Game.Context` GM turns (in the per-turn `FirstImpression` section). The fixed prompt prefix stays unchanged, keeping prompt caching intact.
- **Trust-driven copper price margins (`TalesForge.World.Prices.for_trust/2` and `TalesForge.Game.Chronicle.Pricing`):** guarded (`trust <= -0.2`) adds `+20%`, neutral (`-0.2 < trust < 0.2`) adds `0%`, and warm (`trust >= 0.2`) applies `-10%`, rounded to the nearest integer copper with a minimum of `1` copper. Every quote (`Chronicle.Offers`, `Commands.PriceQuestion`, `SayTrade`, character stock/offer blocks) and purchase (`Commands.TradeBooking`, `Commands.Buy`, `Commands.Offer`) calls this single function and formats displayed prices through `TalesForge.World.money/1`.

## Why

- CHA had no effect outside skill-check rolls, making it a free dump stat.
- Routing CHA through trust keeps one authority for social standing and ensures quoted and charged prices always match to the exact copper.
- Keeping the cue in the dynamic per-turn prompt preserves prompt caching and avoids extra LLM calls.
- Low-CHA players can still talk, ask questions, and trade; they only face cooler receptions and steeper margins until they earn trust.
