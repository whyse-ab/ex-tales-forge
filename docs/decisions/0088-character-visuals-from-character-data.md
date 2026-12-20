# 0088, Character visuals come from the character data, fail loudly and use a supplier adapter

- **Date:** 2026-12-20, Fredrik, issue 1114
- **Status:** accepted (Fredrik 2026-12-20)
- **Decision:**
  - The character data is the one source of a turnaround sheet. `TalesForge.Characters.VisualPrompt` builds the prompt from race, appearance, role or class, demeanor or mood, and conscientiousness. Nobody writes the prompt by hand.
  - A missing or blank visual field stops the build with `{:error, {:missing_visual_fields, fields}}`. `mix visuals.character` names the character, the file and the fields, and exits non-zero. There is no silent fallback.
  - `TalesForge.AI.Image` is the supplier-free door. The xAI code is only in `TalesForge.AI.Image.XAI`. Scenes use the turnaround sheets as reference images.
- **Why:** One source keeps the look of a character the same in the adventure, the GM and the images. A loud stop finds an incomplete character file at once. An adapter makes a change of supplier one new module.
- **Alternatives rejected:**
  - Hand-written prompts for each character.
  - Default values for missing fields.
  - xAI calls straight from the Mix tasks.
- **Link to issue/PR:** #1114
