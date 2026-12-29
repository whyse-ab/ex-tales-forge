# Conversations reuse the game price guard

- **Date:** 2026-12-29
- **Decision:** Admin conversations pass each parsed line through `TalesForge.Game.Checks.NarrationGuard.guard_prices/3` (via `TalesForge.Game.guard_prices/3`) before storing it. The guard checks only sentences that have a price cue and name an offer from either character's stored stock, using base prices with no trust margin. When the guard replaces a line, the stored line keeps the original text in `original`, and the compare page's Fact check cell shows `Corrected:` using `FactCheck` on `original`. A character without offers gets the conversation prompt line "Don't name a price you haven't heard from the seller."
- **Why:** Admin conversations should test what players get in the game, where the narration guard prevents wrong prices. Reusing the guard keeps one source of price logic instead of admin-only prompt rules or a second checker. Keeping the original text on replaced lines keeps price slips visible and countable on the compare page.
- **Alternatives rejected:** Admin-only prompt rules without a guard. Copying price logic into conversations. Editing the shared `priv/prompts/character_voice_system.txt` file. Applying trust margins in conversations.
- **Link to issue/PR:** [Issue #1347](https://github.com/whyse-ab/ex-tales-forge/issues/1347)
