# Portraits: photo quality on a parchment page

2026-12-03. Docs only. Slick's design for generated character portraits, after Fredrik: "Now let us start working on the visuals as per our plan. Let's use Grok Imagine to create photo quality images of the character."

This replaces the "ink wash or woodcut" line in [section 5 of the earlier creation doc](../2026-12-03-character-creation/README.md). It fits the page from [creation v2](../2026-12-03-character-creation-v2/README.md) (direction A, chosen) and the Direction C skin (on for everyone since `UI_MANUSCRIPT` was retired). No image was generated for this doc: the mockup has a labelled placeholder, and test images are run separately with Tales Forge's key.

All character text, scores and prompts below are **examples**, written for this doc. None of it is player data or a measurement.

## In short

1. **One prompt template** builds the prompt only from the character's structured parts: people, calling, past, visible gear, five OCEAN scales (bands 1–3 / 4–7 / 8–10), plus the player's look words, filtered.
2. **Look:** head and shoulders, one warm low light, **3:4**, a warm grade and a thin ink rule done in CSS. The seal is a circle crop of the same image.
3. **Where:** the sealed page, the top of the character sheet, and the Look part during the talk. Nowhere else for now.
4. **When:** on request, not on Begin. Three portraits per character. The initials seal is the fallback at every step.
5. **Cost guard:** the xAI price list shows $0.04 an image for `grok-imagine-image-2.0` and $0.02 for `grok-imagine-image` (docs.x.ai/developers/models, read 3 Dec 2026). The repo prices no image model, so commissioning must refuse to run without a price and without a day cap.

## 1. The prompt template

### How it is built

- **Slots come from structured parts only.** The character's name, story, concerns and every other free text never go in. The one exception is the look words, which pass the filter below.
- **Canon drives the defaults; the player's words add to them.** People, calling and past each map to a fixed cue by their canon id (tables below). If the player's words went outside canon ("ex-smith" next to Miner, "warhammer" as a weapon), the nearest canon id still supplies the defaults and the player's own visual words are added after them, verbatim. Where the two disagree, the player's words win.
- **Player words beat OCEAN cues, which beat defaults.** The prompt says so in one sentence.
- **Always an adult.** The template says "An adult". Look words that name a child or teen (child, kid, boy, girl, teen, baby and the like) are dropped, and the player is told.
- **No negative-prompt field.** The xAI image page lists no `negative_prompt` and no seed (read 3 Dec 2026). So the exclusions are an "Avoid:" sentence plus positive twins in the style lines ("ordinary natural eyes", "matte worn cloth"). A test run should compare with and without the "Avoid:" sentence.

### The template (fixed text, `{slots}`, `[optional parts]`)

An optional part is dropped, brackets included, when its slot is empty.

```text
A candid photographic portrait of {person}, {people_cue}. An adult, {age_phrase}.
{calling_cue}
[{past_cue}]
[The player also said: {past_words}.]
[Details the player gave, use the ones that show in the frame: {look_words}.]
[{gear_cues}.]
{ocean_sentence}
Where the player's details disagree with the cues above, follow the player's details.

Framing: head and shoulders, a 3:4 portrait frame, the face in the upper half with the eyes about a third of the way down, a little room above the head, the body turned slightly off the camera axis.
Light: one warm, low, soft source from one side, a candle or a small window at dusk, falling off into deep brown shadow on the far side of the face. No fill light, no rim light.
Surface: natural skin with pores, lines and weathering; fine film grain; shallow depth of field; an out-of-focus background of dark old plaster or wood. Warm, muted colour: cream highlights, ochre and umber midtones, deep brown shadows, no pure black.
Spirit: an unposed, grounded photograph of an ordinary working person in a medieval-fantasy world, shot on an 85 mm lens. Ordinary natural eyes, matte worn cloth and leather, quiet and understated.
Avoid: any text, letters, runes, symbols, signatures, watermarks, borders or frames; glowing eyes, halos, magic effects, heroic backlight, lens flare, an epic or heroic pose, an aura of destiny, pristine or shiny armour, costume-shop props, a glossy fantasy-art finish; other people; raised hands.
```

### Slots

| Slot | Comes from | Default when empty |
| --- | --- | --- |
| `{person}` | "a man" or "a woman" if the look words say so (he, she, man, woman…) | "a person" |
| `{people_cue}` | People canon id, table below | none (People is required to commission) |
| `{age_phrase}` | Fixed default; dropped if the look words state an adult age | "somewhere between thirty and fifty" |
| `{calling_cue}` | Calling canon id, table below | "none" row |
| `{past_cue}` | Past canon id, table below | sentence dropped |
| `{past_words}` | The player's own past words when they differ from the canon label (≤ 40 characters, filtered) | dropped |
| `{look_words}` | The Look part (the player's words, or the GM's suggestion), filtered, ≤ 200 characters | dropped |
| `{gear_cues}` | Up to two items from the character's inventory that show in a head-and-shoulders frame, by item id, table below | dropped |
| `{ocean_sentence}` | The OCEAN bands, rules below | "A calm, attentive, neutral expression, looking toward the camera." |

Skills, stats, name, story and concerns are not slots.

### People, calling, past

Fixed phrases, one per canon id in `priv/adventures/tin_valley/canon.json`. They are examples to tune in the first test run, not final copy.

**People** (`{people_cue}`)

| id | Phrase |
| --- | --- |
| human | "a human with ordinary, unremarkable features" |
| dwarf | "a dwarf: short, broad and heavy-boned, a thick neck, a wide weathered face and a heavy brow, with the full beard or braids of a dwarf" |
| elf | "an elf: slender and long-faced, fine bones, slightly pointed ears, skin with no glow or sheen" |
| gnome | "a gnome: a small adult, a head shorter than a human, quick bright eyes, a slightly large nose and ears" |
| half_elf | "a half-elf: a human build with a slightly lengthened face and subtly pointed ears" |
| halfling | "a halfling: a small, stocky adult with a broad round face, laugh lines and a relaxed build" |

**Calling** (`{calling_cue}`)

| id | Phrase |
| --- | --- |
| none | "Plain traveller's clothes, nothing that marks a trade of arms or magic." |
| cleric | "A plain wool collar and a small worn charm on a cord at the neck, the stillness of someone used to listening." |
| druid | "Weather-browned skin, layered wool and leather in earth tones, a feather or twig knotted into the hair." |
| ranger | "A hooded travelling cloak, wind-reddened cheeks, the narrowed eyes of someone who watches distances." |
| thief | "A hood pushed back, a lean face, a quick sidelong look, dark plain clothes that blend in." |
| warrior | "A battered leather or mail collar showing at the neck, a steady hard stare, a heavy set to the shoulders, wear from use and not from polish." |
| wizard | "A worn high-collared coat over a plain shirt, tired eyes from reading by candle, hair left uncombed; no pointed hat." |

**Past** (`{past_cue}`)

| id | Phrase |
| --- | --- |
| laborer | "Work-roughened skin, a sun-darkened neck, patched coarse linen." |
| innkeep | "A clean but stained apron strap on one shoulder, a warm, tired face." |
| barkeep | "Rolled sleeves, a rag over one shoulder, a patient, level look." |
| merchant | "Good wool gone travel-worn, a neat collar, a measuring gaze." |
| guard | "A padded collar, the straight back of someone used to long watches." |
| soldier | "Old campaign wear, a faded strip of cloth at the shoulder, tired, steady eyes." |
| hunter | "A hood trimmed with fur, a leather cord with a small bone toggle, wind-chapped skin." |
| miner | "Grey dust worked into the skin and the creases of the face, a squint from long work in the dark, a faded wool cap or cloth wrapped on the head." |
| priest | "A plain undyed collar, a calm, composed face." |
| scholar | "Pale from indoors, a squint from reading by candle, a worn coat with ink on the cuffs." |
| thief | "A forgettable face and plain clothes made to blend in." |
| noble | "Fine cloth gone shabby with travel, an upright bearing, soft skin weathered by the road." |

No scars, stumps or signature marks come from these tables. Those are the player's to write, in the look words.

**Gear** (`{gear_cues}`): a map by inventory item id, only for things that show above the chest. Anything unmapped is skipped, and raw item names are never put in the prompt. Two entries are known from Elara's pack; the rest need writing: `travel_cloak` → "a travelling cloak, rain-darkened, pinned at the throat"; `hunting_knife` → not shown (it hangs at the belt, below the frame).

### OCEAN to cues (1–10, bands)

Adapted from Case's 1–7 sketch (`mapping.md`). A score of 4–7 adds nothing, so a character with middling scores gets a quiet portrait.

| Trait | Low, 1–3 | Middle, 4–7 | High, 8–10 |
| --- | --- | --- | --- |
| **E**xtraversion | "a guarded, angled stance with one shoulder turned in and the gaze drifting off to one side, no smile" | no cue | "an open stance square to the camera, a direct gaze, the trace of a smile" |
| **A**greeableness | "a set jaw, a tight mouth, flat level brows" | no cue | "soft brows, relaxed shoulders, a loose, easy mouth" |
| **N**euroticism | "a calm, settled weight, a slow and steady gaze" | no cue | "a tense, watchful look, brows slightly raised, a tight neck" |
| **C**onscientiousness | "frayed edges, collar askew, hair and beard left untended, clothes thrown on" | no cue | "neat mends, a straight collar, combed hair or a trimmed beard, an upright, careful bearing" |
| **O**penness | "plain, drab, practical clothes in undyed or faded cloth, nothing decorative" | no cue | "a touch of colour in the clothes and one small odd trinket at the collar; an unusual cut or layering" |

How the sentence is built:

1. Take a cue for every trait outside the middle band (1–3 or 8–10).
2. Keep at most three, in this order: E, A, N, C, O. A stranger reads face and posture first, so those come first.
3. Join them with semicolons as `{ocean_sentence}`. If none qualify, the default calm sentence in the slot table is used.
4. Cues stay on face, posture, clothes and grooming. None points at the hands.

Where each cue shows: **E, A, N** are expression and posture. **C** is grooming and the wear of the clothes. **O** is colour and cut. When extremes crowd out C and O, the wear and colour still come from the past and calling cues.

### The look words filter

The look words are the only free text in the prompt. Before use:

- At most 200 characters (the stored `appearance` is capped at 300), plain text only, with markup, URLs and control characters removed.
- Dropped if it addresses the image maker ("make it", "ignore", "in the style of", "photo of"), names a real person or a brand, or names a child or teen.
- If anything is dropped, the player sees the page's Look line unchanged and one plain note that part of it wasn't used for the portrait. The prompt itself is never shown to the player or editable by them.

### Worked examples (examples, not data)

**Example 1: the dwarf from creation v2.** The page after turn 2 of the v2 doc: People Dwarf ✒ "dwarven", Calling Warrior ✒ "warhammer warrior", Past Miner ✒ "ex-miner" (the first-line "ex-smith" was replaced). Look is the GM's suggestion from that page. The OCEAN scores are example values read off the doc's word scales: O 4, C 6, E 3, A 3, N 4. E and A are low; the rest are in the middle band. Gear: none mapped (the warhammer is in the look words).

```text
A candid photographic portrait of a man, a dwarf: short, broad and heavy-boned, a thick neck, a wide weathered face and a heavy brow, with the full beard or braids of a dwarf. An adult, somewhere between thirty and fifty.
A battered leather or mail collar showing at the neck, a steady hard stare, a heavy set to the shoulders, wear from use and not from polish.
Grey dust worked into the skin and the creases of the face, a squint from long work in the dark, a faded wool cap or cloth wrapped on the head.
Details the player gave, use the ones that show in the frame: a short soot-grey beard, burn scars up both forearms, the warhammer worn across his back.
a guarded, angled stance with one shoulder turned in and the gaze drifting off to one side, no smile; a set jaw, a tight mouth, flat level brows.
Where the player's details disagree with the cues above, follow the player's details.

Framing: …(fixed block, as in the template)
```

If the player had kept the first-line state (Past "ex-smith", nearest canon Laborer), only two lines change: the past line becomes the laborer phrase ("Work-roughened skin, a sun-darkened neck, patched coarse linen."), and a new line follows it: "The player also said: ex-smith."

The look words mention burn scars on the forearms. The head-and-shoulders crop will likely hide them, which is why the sentence says "use the ones that show in the frame".

**Example 2: Elara (quick start).** From `priv/adventures/tin_valley/characters/elara_voss.json`: race human, OCEAN O 7, C 5, E 6, A 6, N 4, inventory `travel_cloak` and `hunting_knife`. The file has no calling, past, appearance or age. "Herself" in her concern is the only sign of sex, so `{person}` is "a woman" in this example. Every OCEAN score is in the middle band, so no OCEAN cue is added. She gets a quiet, plain portrait by design.

```text
A candid photographic portrait of a woman, a human with ordinary, unremarkable features. An adult, somewhere between thirty and fifty.
Plain traveller's clothes, nothing that marks a trade of arms or magic.
a travelling cloak, rain-darkened, pinned at the throat.
A calm, attentive, neutral expression, looking toward the camera.
Where the player's details disagree with the cues above, follow the player's details.

Framing: …(fixed block, as in the template)
```

`hunting_knife` is skipped because it is below the frame. A player who wants her to look like more than that adds look words.

**Gaps seen while writing the examples.** There is no sex or gender part on the page, so `{person}` falls back to "person" unless the look words say otherwise. And for Elara the age phrase is only a style default: the repo says nothing about her age.

## 2. The look

![Mockup at 1280 px (example, placeholder photo)](mockup-1280.jpg)

![Mockup at 390 px (example, placeholder photo)](mockup-390.jpg)

[`mockup.html`](mockup.html) is the source. The photo is a labelled placeholder. The dashed lines are a framing guide, not an image.

- **Aspect: 3:4.** The xAI image API offers 1:1, 3:4, 2:3 and others, but not 4:5 (read 3 Dec 2026). Head and shoulders needs height, and 3:4 is the nearest portrait ratio on offer. At 390 px the plate is about 230 px wide. If 4:5 reads better on the page, CSS can crop 3:4 to 4:5 and lose a sliver of the top and bottom. No second generation is needed.
- **One image, two crops.** Generate 3:4 once. The seal is a CSS circle over the top 75% of the same file (`object-fit: cover; object-position: 50% 30%`). The framing line ("eyes about a third of the way down") keeps the face inside that window. Test images should check it.
- **Framing:** head and shoulders, a little room above, body slightly turned. Nothing below the chest.
- **Light:** one warm, low, soft source, a candle or a dusk window. It matches the page's candlelit parchment and keeps the faces moody without glow or backlight, which are the "chosen one" tells.
- **Palette, tied to the Direction C tokens.** Highlights should read near the page's `#f4ead2`, shadows near the ink `#2a2016` rather than black, and midtones in ochre and umber. The rubric `#9b2d20` stays on the seal ring and the gold `#d4b06a` on the button. The hex codes are a visual check for test images and are not put in the prompt, since a model may draw them as text.
- **On the page (all CSS, none in the image):**
  - a thin ink rule (`1px #2a2016`) around a 6 px parchment mat, the "plate";
  - a warm grade on the photo, starting at `sepia(.16) saturate(.92) contrast(1.02)` (starting values, to tune on real images);
  - a soft inset shadow in the mat colour, so the photo edge melts into the mat;
  - on the seal, the same double rubric ring the initials seal has now.
  - A deckled edge is possible with an SVG filter, but it costs more and is not needed. Skipped.
- **Size:** request the default 1k. Whether 2k costs more is not stated on the pricing page.

## 3. Where it appears

| Place | Shape | Recommendation |
| --- | --- | --- |
| **Sealed page**, beside the name and opening paragraph | 3:4 plate, 230 px wide on laptop; centred above the name on a phone | **Yes.** This is where "Commission a portrait" lives. |
| **Top of the character sheet** in play (slice 4) | Circle seal, 72–76 px | **Yes.** Reads `definition["portrait_url"]`; the initials seal when empty, as for NPCs today. |
| **The Look part** during the talk (creation v2) | The same circle seal in the page header, and a small "Commission a portrait" link under Look | **Yes.** Look is the part the player can see feeding it. |
| The story column, scene plates, NPC portraits | – | **Not in this slice.** NPCs and scenes are a different job with a different prompt. |

A tap on the circle seal opens the 3:4 plate in a sheet, so the full portrait is always one tap away.

## 4. When it is made

**On request, not on Begin.** Reasons:

- Begin is the moment to start playing. The first scene must not wait on an image, and a failed image must not touch it.
- The player may not want one, may not like the first, or may keep changing the Look part. Auto-generating at Begin spends the money before they have chosen.
- No price or cap is set today (section 5). On request, spending is a visible player action that can be counted and refused.

I see no case for auto-generating on Begin.

**The flow:**

- **Available** as soon as People and Calling are on the page, during the talk and after sealing, and later from the character sheet.
- **Three portraits per character** (the first and two redos). At the published $0.04 that is at most $0.12 a character. Fredrik can change the number; it is one line in the setup.
- **Built from, one line** under the plate: "Painted from: dwarf · warrior · miner · your look words". Edit Look, then commission again.
- **Keep the previous.** A new portrait never overwrites the last one until the player picks. Keep the current and the previous; "Use the earlier one" swaps them. Older ones are dropped.
- **Stale line:** if a part changed after the portrait was made, a quiet line says so ("The page changed since this one was painted"). It never regenerates by itself.
- **While it is painting:** the initials seal stays. The button reads "Being painted…" with a thin gold shimmer (static under reduced motion). The page stays usable and "Begin the tale" is not held up. xAI offers a deferred mode (`deferred: true`, then poll) if the request should not hold a connection.
- **If it fails** (timeout, service error, no image back): the seal stays, the plain line "The portrait didn't come. It didn't count against your three." and "Try again". No automatic retry, because each try may cost.
- **If moderation holds it back:** the same, with "The image service held this one back. Try changing your look words." The prompt is never echoed. The xAI response carries a moderation flag (`respect_moderation` in the SDK); the REST field name should be confirmed in the first test run.
- **At the cap, or without a price:** the button is off, with one plain line ("Portraits are resting today"). Same as the GM's "resting" line.

## 5. What the system has to guarantee

1. **No price, no call.** Add the image model's per-image price to config. `:llm_prices` is per million tokens and has no image model, so an unpriced call sums as $0 and would never trip a cap. The xAI list shows `grok-imagine-image` at $0.02 and `grok-imagine-image-2.0` at $0.04 (read 3 Dec 2026). Commissioning must refuse to run if the model has no price, and must prefer the cost billed in the response when there is one.
2. **No day cap, no call.** `AI_CAP_DAY_USD` is "unset = off", and the hobby-mode doc says it is not set on prod; the decided value is 5 and setting it needs Fredrik's go. Commissioning must refuse when no day cap is set, check `check_spend_caps` before every call, and record the cost as an `ai_calls` row with its own purpose. That check is also the off-switch, so the feature needs no separate flag.
3. **A per-character limit** (three, section 4) and a small per-draft ceiling on calls that failed or were held back, so a stuck button can't loop.
4. **Prompt slots from structured parts only**, built on the server. Name, story and concerns never enter. The look words go through the filter in section 1, and the player cannot see or edit the prompt.
5. **Storage:** xAI returns temporary URLs by default, so the image must be downloaded when it arrives (or requested as base64) and stored by us. The old port doc points to Tigris. Store the 3:4 original; CSS does the crops.
6. **Kept with the character:** the slot values and the final prompt text, the model name and parameters (aspect, resolution, quality), the model the response reports, the request id, the cost, the moderation result and the time. There is no seed on the xAI image API, so a portrait can't be replayed from a seed. The stored image is the record.
7. **Fallback everywhere:** every place that shows a portrait falls back to the initials seal. A missing, deleted or failed portrait must never break a page.

**What the test images should settle** (checks, not tasks):

- Does any text, rune or frame appear? Does the "Avoid:" sentence help, or do the positive lines do it alone?
- Do the bands show? One test per trait at 1 and at 10 against the same identity, as in Case's A/B pair.
- Do "chosen one" tells creep in (glow, halo, heroic light) on the warrior and wizard callings?
- Does the circle crop keep the face on every test image?
- `grok-imagine-image` against `grok-imagine-image-2.0`, and `quality` low against medium, with the cost read from each response.
- Do the six peoples read as adults, and as themselves (dwarf, gnome, halfling in particular)?

## Questions for Fredrik

1. **Three portraits per character** (one plus two redos), or fewer?
2. **`AI_CAP_DAY_USD=5` on prod.** It is decided in the hobby-mode doc, but the Fly secret isn't set. Portraits stay off until it is, and setting it needs your go.
3. **Photo or something softer?** The earlier doc said ink wash or woodcut; you asked for photo quality. This doc follows you. Only say if a first batch looks too modern beside the parchment.
