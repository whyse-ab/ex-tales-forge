# 0096, Explicit stranger cue frontmatter

- **Date:** 2026-12-21, issue 1142
- **Status:** accepted (2026-12-21)
- **Decision:**
  - Character markdown files accept an explicit `cue:` frontmatter field for the short label shown to a player who does not know the character's name.
  - `TalesForge.World.Pack` parses `"cue"` into the NPC definition, `TalesForge.Game.Chronicle.Start` records it on the character's `thing` fact, `TalesForge.Game.Chronicle.Names.strangers/2` includes it in the stranger map, and `TalesForge.Game.PlayPanel` shows it before falling back to `TalesForge.Game.Chronicle.Appearance.cue/1`.
  - `TalesForge.Game.Chronicle.Appearance.cue/1` remains as the fallback for characters without an explicit `cue:`, keeping comma-separated parts until the cue has at least three words so coordinate adjectives do not chop mid-phrase.
- **Why:** Splitting `Appearance` prose on the first comma chopped coordinate-adjective openings into broken fragments such as "A straight-backed", "Huge", or "Lean". An explicit `cue:` gives writers direct control over the stranger label while keeping a safe fallback when none is authored.
- **Alternatives rejected:**
  - Relying only on heuristic splitting of `Appearance` prose for all characters.
  - Duplicating the cue in a separate lookup table outside the character markdown files.
- **Link to issue/PR:** #1142, #1137
