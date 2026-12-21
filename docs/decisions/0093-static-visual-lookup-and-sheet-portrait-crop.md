# 0093, Serve place shots and portraits by static path convention and crop portraits from turnaround sheets

- **Date:** 2026-12-21, Fredrik, issue 1129
- **Status:** accepted (Fredrik 2026-12-21)
- **Decision:**
  - `TalesForge.Visuals` resolves place shots and character portraits by file presence under `priv/static/images/` (checking `.webp`, `.jpg`, `.jpeg`, `.png` in that order):
    - Place image: `priv/static/images/places/<adventure>/<place_id>.<ext>` -> `/images/places/<adventure>/<place_id>.<ext>`
    - Character portrait: `priv/static/images/characters/<adventure>/<character_id>_portrait.<ext>` -> `/images/characters/<adventure>/<character_id>_portrait.<ext>`
  - Adventure `.md` and `.json` files do not duplicate image URLs. Missing files resolve to `nil`, and the UI keeps its existing place placeholder or initials seal.
  - `mix visuals.place` writes to `priv/static/images/places/<adventure>/<place_id>.<ext>` by default.
  - `mix visuals.portrait` crops a square head-and-shoulders WebP portrait from the left (front) view of an approved turnaround sheet (`<id>_sheet.<ext>`). Missing sheets or missing local image tools (`magick` or `ffmpeg`) stop the task with an alert.
- **Why:** File presence removes manual URL bookkeeping from adventure data and lets existing and new sessions pick up added art at once. Cropping portraits from approved turnaround sheets is free, instant, and keeps face identity consistent.
- **Alternatives rejected:**
  - Hand-maintaining `scene_image_url` and `portrait_url` fields in every adventure place and character file.
  - Calling the image API a second time to generate separate portraits that can drift from the turnaround sheet.
- **Link to issue/PR:** #1129
