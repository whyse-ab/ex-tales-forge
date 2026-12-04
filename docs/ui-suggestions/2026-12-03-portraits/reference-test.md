# PARKED — portraits are words only

Fredrik, 05:51 Europe/Stockholm: "let's go with words only. they still look too neat."

Commissioned portraits use **words-only** prompts on `POST /v1/images/generations`. Do not run Tests 1 or 2 (style-reference edits) for portraits. This file is kept for a possible later **turnaround** use (Test 3: a 16:9 sheet from a finished master on the edits endpoint). Until that slice is opened, leave these calls.

---

# Reference-image and turnaround tests (do not use these calls as the prod default)

Fredrik, 05:12 Europe/Stockholm: he made the four reference images himself with Grok Imagine on his own account (the original prompt is lost), so they are OK to use. Copies also live in the game repo under `docs/ui-suggestions/2026-12-03-portraits/refs/` (the mage is stored there as a JPEG under 1 MB). This file does not run the call.

Sources, on the shared box:

- `/workspace/case-chargen/portraits/fredrik-dwarf-reference.jpg`
- `/workspace/case-chargen/portraits/fredrik-ref-ranger-1.jpg`
- `/workspace/case-chargen/portraits/fredrik-ref-ranger-2.jpg`
- `/workspace/case-chargen/portraits/fredrik-ref-mage.png` (repo copy is `fredrik-ref-mage.jpg`)

Grok Imagine can take an input image, but only on the **edits** endpoint, not on `/v1/images/generations`. Model: `grok-imagine-image-2.0`. Up to five source images. Sources, read 4 Dec 2026: https://docs.x.ai/developers/model-capabilities/images/editing , https://docs.x.ai/developers/model-capabilities/images/multi-image-editing , https://docs.x.ai/developers/models/grok-imagine-image-2.0 , https://docs.x.ai/developers/migration/imagine-image-quality-nov-2

Price, from those pages: **$0.01 per input image**, plus the output (2K low $0.06, 2K medium $0.08). `quality: auto` currently serves **medium** on edits, so pin `quality` to `medium` for this look. Prefer the cost in the response.

The edits docs are written for changing a picture that already has the right subject and layout. A full new prompt can restage the scene (prompting guide). That is what Tests 1 and 2 want: one new 9:16 mid-thigh master, not a copy of a turnaround sheet. Always set `aspect_ratio` to `9:16` on those two, otherwise the output follows the first image.

Run **words-only first** on `/v1/images/generations` (dwarf, profile A, profile B: each body file + `fixed_block.txt` + `avoid.txt`), then the three edit tests below.

Common preface (Tests 1 and 2). Keep it, so the model matches gear detail, materials and silhouette only, with no photographic realism, and does not copy a character, their gear, or the multi-view layout:

```text
Style and rendering reference only; match the gear detail, materials and silhouette of the input only, with no photographic realism. Do not copy the character, the gear, or the multi-view layout. Do not match the near-photographic faces or skin, and do not match soft even lighting or a glowing wrap; lighting follows the lines below. Gear and clothes come only from the lines below. Produce a single 9:16 waist-up to mid-thigh character portrait. The bottom edge of the frame crosses the thighs, above the knees. No knees, shins, feet or floor in frame.
```

For Test 1 only, append this sentence to the preface, so the dwarf reference may also inform the proportions:

```text
The input may also inform the dwarf's massive barrel chest, thick arms, huge hands, big head, heavy brow and grim lined face. Do not use the reference's short legs to pull a full-length figure; crop from the top of the head to just below the belt.
```

---

## Test 1 — dwarf body, one dwarf reference

Concatenate, in order: the Test 1 preface, then `dwarf.txt`, then `fixed_block.txt`, then `avoid.txt`. One input image. Expected cost at 2K medium: **about $0.09** ($0.01 input + $0.08 output).

```bash
REF=/workspace/case-chargen/portraits/fredrik-dwarf-reference.jpg
PROMPTS=/workspace/bobby/portrait-test/prompts
PREFACE='Style and rendering reference only; match the gear detail, materials and silhouette of the input only, with no photographic realism. Do not copy the character, the gear, or the multi-view layout. Do not match the near-photographic faces or skin, and do not match soft even lighting or a glowing wrap; lighting follows the lines below. The input may also inform the dwarf's massive barrel chest, thick arms, huge hands, big head, heavy brow and grim lined face. Do not use the reference's short legs to pull a full-length figure; crop from the top of the head to just below the belt. Gear and clothes come only from the lines below. Produce a single 9:16 waist-up to mid-thigh character portrait. The bottom edge of the frame crosses the thighs, above the knees. No knees, shins, feet or floor in frame.'
PROMPT=$(printf '%s\n\n%s\n%s\n%s\n' "$PREFACE" "$(cat "$PROMPTS/dwarf.txt")" "$(cat "$PROMPTS/fixed_block.txt")" "$(cat "$PROMPTS/avoid.txt")")

jq -n --arg prompt "$PROMPT" --arg b64 "$(base64 -w0 "$REF")" '{
  model: "grok-imagine-image-2.0",
  prompt: $prompt,
  image: {url: ("data:image/jpeg;base64," + $b64), type: "image_url"},
  aspect_ratio: "9:16",
  resolution: "2k",
  quality: "medium",
  response_format: "b64_json"
}' | curl -sS -X POST https://api.x.ai/v1/images/edits \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $XAI_API_KEY" \
  -d @-
```

JSON shape of the body:

```json
{
  "model": "grok-imagine-image-2.0",
  "prompt": "<preface + dwarf.txt + fixed_block.txt + avoid.txt>",
  "image": { "url": "data:image/jpeg;base64,<…>", "type": "image_url" },
  "aspect_ratio": "9:16",
  "resolution": "2k",
  "quality": "medium",
  "response_format": "b64_json"
}
```

Judge against the words-only dwarf: does the build read as massive, grim and heavy (heavily muscled barrel chest, thick arms, weathered lined face, a strong straight or hooked broad nose, huge hands, heavy brow, long braided beard), not cute, not a bulb nose, not a rounded small body, without taking the reference's plate, anvil buckle, cloak or axe? Is he framed from the top of the head to just below the belt, filling the frame with chest, arms and beard, with no legs, boots or floor? The face should read as grounded heroic fantasy, mature and adult, not a near-photographic likeness and not an animated-feature look.

---

## Test 2 — profile A, two style references (ranger-1 and the mage)

Same preface (without the dwarf-proportion sentence), then `profile-a.txt` + `fixed_block.txt` + `avoid.txt`. Two input images as `images`. Profile A is the one that still showed boots in the 05:06 words-only run, so this also checks the tightened framing. Expected cost at 2K medium: **about $0.10** ($0.02 input + $0.08 output).

```bash
REF1=/workspace/case-chargen/portraits/fredrik-ref-ranger-1.jpg
REF2=/workspace/case-chargen/portraits/fredrik-ref-mage.png
PROMPTS=/workspace/bobby/portrait-test/prompts
PREFACE='Style and rendering reference only; match the gear detail, materials and silhouette of the input only, with no photographic realism. Do not copy the character, the gear, or the multi-view layout. Do not match the near-photographic faces or skin, and do not match soft even lighting or a glowing wrap; lighting follows the lines below. Gear and clothes come only from the lines below. Produce a single 9:16 waist-up to mid-thigh character portrait. The bottom edge of the frame crosses the thighs, above the knees. No knees, shins, feet or floor in frame.'
PROMPT=$(printf '%s\n\n%s\n%s\n%s\n' "$PREFACE" "$(cat "$PROMPTS/profile-a.txt")" "$(cat "$PROMPTS/fixed_block.txt")" "$(cat "$PROMPTS/avoid.txt")")

jq -n --arg prompt "$PROMPT" \
  --arg b64a "$(base64 -w0 "$REF1")" \
  --arg b64b "$(base64 -w0 "$REF2")" \
  --arg t2 "image/png" '{
  model: "grok-imagine-image-2.0",
  prompt: $prompt,
  images: [
    {url: ("data:image/jpeg;base64," + $b64a), type: "image_url"},
    {url: ("data:" + $t2 + ";base64," + $b64b), type: "image_url"}
  ],
  aspect_ratio: "9:16",
  resolution: "2k",
  quality: "medium",
  response_format: "b64_json"
}' | curl -sS -X POST https://api.x.ai/v1/images/edits \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $XAI_API_KEY" \
  -d @-
```

JSON shape of the body:

```json
{
  "model": "grok-imagine-image-2.0",
  "prompt": "<preface + profile-a.txt + fixed_block.txt + avoid.txt>",
  "images": [
    { "url": "data:image/jpeg;base64,<ranger-1>", "type": "image_url" },
    { "url": "data:image/png;base64,<mage>", "type": "image_url" }
  ],
  "aspect_ratio": "9:16",
  "resolution": "2k",
  "quality": "medium",
  "response_format": "b64_json"
}
```

If you use the repo JPEG of the mage instead of the PNG, change the second data URI to `data:image/jpeg;base64,…`. Judge: does A match the gear detail, materials and silhouette of the references, with no photographic realism in the face or skin, and without taking the ranger's bow, cloak or sword, or the mage's staff, crystal, cloak or bodice? Does the frame end as a waist-up to mid-thigh portrait, with the bottom edge crossing the thighs above the knees, and with no knees, shins, feet or floor? The face should read as grounded heroic fantasy, mature and adult, not a photo-real person in costume and not an animated-feature look.

---

## Test 3 — turnaround sheet from a finished master

Do this after a 9:16 master exists (words-only or an edit). The input is that master, not a style reference. Use `turnaround.txt` as the whole prompt. **Do not append** `fixed_block.txt` or `avoid.txt`: those ban a full-length figure, feet and boots, which this sheet needs.

`aspect_ratio` must be **`16:9`**. Expected cost at 2K medium: **about $0.09** ($0.01 input + $0.08 output).

```bash
MASTER=/path/to/the/9-16-master.jpg
PROMPTS=/workspace/bobby/portrait-test/prompts

jq -n --arg prompt "$(cat "$PROMPTS/turnaround.txt")" --arg b64 "$(base64 -w0 "$MASTER")" '{
  model: "grok-imagine-image-2.0",
  prompt: $prompt,
  image: {url: ("data:image/jpeg;base64," + $b64), type: "image_url"},
  aspect_ratio: "16:9",
  resolution: "2k",
  quality: "medium",
  response_format: "b64_json"
}' | curl -sS -X POST https://api.x.ai/v1/images/edits \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $XAI_API_KEY" \
  -d @-
```

JSON shape of the body:

```json
{
  "model": "grok-imagine-image-2.0",
  "prompt": "<contents of turnaround.txt>",
  "image": { "url": "data:image/jpeg;base64,<master>", "type": "image_url" },
  "aspect_ratio": "16:9",
  "resolution": "2k",
  "quality": "medium",
  "response_format": "b64_json"
}
```

Judge: three full-body views (front, right side, back) of the same person and gear as the master, on mid-grey, with the same hard directional key and real contrast, no labels, no mid-thigh crop, no change of face or kit. The face should stay grounded heroic fantasy, mature and adult, not become photo-real and not drift into an animated-feature look.

---

## Costs at a glance (2K medium, billed figures may differ)

| Call | Inputs | Expected |
| --- | --- | --- |
| Words-only master (`/v1/images/generations`) | 0 | ~$0.08 |
| Test 1 (dwarf + one ref) | 1 | ~$0.09 |
| Test 2 (profile A + two refs) | 2 | ~$0.10 |
| Test 3 (turnaround from a master) | 1 | ~$0.09 |
| Prod default, if both the words-only master and the turnaround are kept | 0 then 1 | ~$0.17 per character |

The unpriced-call rule still applies. Read the cost from the response.
