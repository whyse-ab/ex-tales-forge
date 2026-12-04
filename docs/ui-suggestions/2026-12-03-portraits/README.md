# Portraits: a video-ready master, cropped onto the page

2026-12-03, updated 2026-12-04. Docs only. Slick's design for generated character portraits, after Fredrik: "Now let us start working on the visuals as per our plan. Let's use Grok Imagine to create photo quality images of the character," and later, "Remember to create the images needed to create videos." The first test of six portraits (4 Dec) led him to drop the photo-real wording: "Photo-real made the dwarf look like a human with dwarfish traits, not a fantasy dwarf." The style is now a stylised 3D film look, like a high-end animated feature.

This replaces the "ink wash or woodcut" line in [section 5 of the earlier creation doc](../2026-12-03-character-creation/README.md). It fits the page from [creation v2](../2026-12-03-character-creation-v2/README.md) (direction A, chosen) and the Direction C skin (on for everyone since `UI_MANUSCRIPT` was retired). No image was generated for this doc: the mockup has a labelled placeholder, and test images are run separately with Tales Forge's key.

All character text, scores and prompts below are **examples**, written for this doc. None of it is player data or a measurement.

## Decisions (Fredrik, 2026-12-03)

Fredrik, 21:59 and 22:01 Europe/Stockholm, relayed by Case.

1. **`AI_CAP_DAY_USD=10` on prod** (not the 5 in the hobby-mode doc). Case will set the Fly secret when the Mac is online. Commissioning still refuses to run without a price and without a day cap.
2. **One image per character**, not three, and no redo. A failed or moderated attempt that produces no image does not use it up.
3. **A Pronouns part** is added to the direction A page. Suggested chips: he/him, she/her, they/them, plus the player's own words. The prompt uses a `{gender_noun}` slot (`man`, `woman`, or `person`). Scale copy follows that part, and uses they/their until it is set.
4. **Photo-real was decided** as Fredrik's own wish, and the ink-wash question was dropped. Revised the next morning after the first test; see [4 Dec](#decisions-fredrik-2026-12-04-0447).
5. **The one image is a video-ready master** (22:01). Grok Imagine image-to-video can animate it later. The 3:4 plate and the circular seal are crops of that same file, so the character stays consistent.

## Decisions (Fredrik, 2026-12-04, 04:47)

Fredrik, 04:47–04:48 Europe/Stockholm, after the six test portraits, relayed by Case.

1. **Drop all photo-real wording** ("photographic", "85 mm", "pores", "film grain", "candid photograph", and the like). Photo-real made the dwarf look like a human with dwarfish traits, not a fantasy dwarf.
2. **New style: a stylised 3D film look**, like a high-end animated feature. Described in generic terms (stylised proportions, sculpted forms, soft subsurface skin, painterly textures, expressive faces); no studio or film is named. The warm, low, one-sided candle light, the muted palette, the clean even background, the 9:16 three-quarter video-ready framing, and the Avoid line are kept. The Avoid line gave cleaner backgrounds; it now also names photorealism and photographic skin texture.
3. **People cues read as their own fantasy folk**, not as humans with a few traits. A dwarf is stocky and broad, about the height of a human's chest, with a big head and hands, deep-set eyes under a heavy brow, a broad nose, and a long braided beard. The whole people table is rewritten the same way from the existing canon list, with no new canon.
4. **OCEAN cues are stronger.** In the test, profiles A and B differed mainly in clothing. Face (brow, mouth set, gaze), posture (shoulders, head tilt, weight) and expression are pushed further, as a held disposition, not a mid-gesture. Face and posture cues come before clothing cues in the sentence.

## In short

1. **One prompt template** builds the prompt only from the character's structured parts: pronouns (`{gender_noun}`), people, calling, past, visible gear, five OCEAN scales (bands 1–3 / 4–7 / 8–10, with a strong held disposition in the face and posture so two profiles can be told apart, still a rest that can be animated), plus the player's look words, filtered.
2. **Look:** a stylised 3D film master, **9:16**, three-quarter length, cropped at mid-thigh, with modest headroom and the figure filling the frame, in warm candlelight. The sealed-page plate is a **3:4** crop; the seal is a circle crop. Both come from the same file. The grade, ink rule and mat are done in CSS.
3. **Where:** the sealed page, the top of the character sheet, and the Look part during the talk. Nowhere else for now.
4. **When:** on request, not on Begin. One master per character. The initials seal is the fallback at every step.
5. **Cost guard:** the xAI price list shows per-image prices for `grok-imagine-image` and `grok-imagine-image-2.0`, now also tiered by resolution on the pricing page (docs.x.ai, read 3 Dec 2026). The repo prices no image model, so commissioning must refuse to run without a price and without a day cap. The decided day cap is **$10**.
6. **Video is later.** This slice stores the master and what video will need. It does not generate a clip.

## 1. The prompt template

### How it is built

- **Slots come from structured parts only.** The character's name, story, concerns and every other free text never go in. The one exception is the look words, which pass the filter below.
- **Canon drives the defaults; the player's words add to them.** People, calling and past each map to a fixed cue by their canon id (tables below). If the player's words went outside canon ("ex-smith" next to Miner, "warhammer" as a weapon), the nearest canon id still supplies the defaults and the player's own visual words are added after them, verbatim. Where the two disagree, the player's words win.
- **Player words beat OCEAN cues, which beat defaults.** The prompt says so in one sentence.
- **Always an adult.** The template says "An adult". Look words that name a child or teen (child, kid, boy, girl, teen, baby and the like) are dropped, and the player is told.
- **`{gender_noun}` comes from the Pronouns part**, not from a guess: he/him → `man`, she/her → `woman`, they/them, unset, or the player's own words → `person`.
- **No negative-prompt field.** The xAI image page lists no `negative_prompt` and no seed (read 3 Dec 2026). So the exclusions are an "Avoid:" sentence plus positive twins in the style lines ("stylised proportions", "sculpted forms", "painterly textures", "a neutral rest that can be animated"). The first test kept the Avoid line, which gave cleaner backgrounds; the rerun uses Avoid only.

### The template (fixed text, `{slots}`, `[optional parts]`)

An optional part is dropped, brackets included, when its slot is empty.

```text
A stylised 3D film portrait of a {gender_noun}, {people_cue}. An adult, {age_phrase}.
{calling_cue}
[{past_cue}]
[The player also said: {past_words}.]
[Details the player gave, use the ones that show in the frame: {look_words}.]
[{gear_cues}.]
{ocean_sentence}
Where the player's details disagree with the cues above, follow the player's details.

Framing: a 9:16 video-ready master, three-quarter length, cropped at mid-thigh; the frame ends at mid-thigh, so no knees, feet or boots are visible. The head sits in the top third with modest headroom. The figure fills most of the frame width, so the face is large. Both hands and any gear sit inside the frame, not cut by any edge. Weight even, or a slight natural stance; arms relaxed at the sides or one hand lightly at the belt; mouth closed, expressive unglowing eyes, a neutral rest that can be animated. Do not crop at the wrists, the weapon tips, or the top of the head.
Light: one warm, low, soft source from one side, a candle or a small window at dusk, falling off into deep brown shadow on the far side of the face. No fill light, no rim light.
Surface: stylised proportions, sculpted forms, soft subsurface skin, painterly textures, expressive faces; a clean, even background of dark old plaster or wood, uncluttered and consistent, with no other furniture competing for the eye. Warm, muted colour: cream highlights, ochre and umber midtones, deep brown shadows, no pure black.
Spirit: a stylised 3D film look, in the manner of a high-end animated feature: sculpted forms, painterly cloth and leather, quiet and understated. A still first frame, ready to be animated.
Avoid: photorealism, photographic skin texture; any text, letters, runes, symbols, signatures, watermarks, borders or frames; glowing eyes, halos, magic effects, heroic backlight, lens flare, an epic or heroic pose, an aura of destiny, pristine or shiny armour, costume-shop props, a glossy fantasy-art finish; other people; feet, boots, knees, visible floor, a full-length figure, empty space below the figure; hands, weapons or the head cut by the frame edge; a wide or clenched gesture that locks the pose.
```

### Slots

| Slot | Comes from | Default when empty |
| --- | --- | --- |
| `{gender_noun}` | The Pronouns part: he/him → man, she/her → woman, they/them or the player's own words → person | "person" |
| `{people_cue}` | People canon id, table below | none (People is required to commission) |
| `{age_phrase}` | Fixed default; dropped if the look words state an adult age | "somewhere between thirty and fifty" |
| `{calling_cue}` | Calling canon id, table below | "none" row |
| `{past_cue}` | Past canon id, table below | sentence dropped |
| `{past_words}` | The player's own past words when they differ from the canon label (≤ 40 characters, filtered) | dropped |
| `{look_words}` | The Look part (the player's words, or the GM's suggestion), filtered, ≤ 200 characters | dropped |
| `{gear_cues}` | Up to two items from the character's inventory that show in a three-quarter frame, by item id, table below | dropped |
| `{ocean_sentence}` | The OCEAN bands, rules below | "A calm, attentive, neutral rest, looking toward the camera, ready to be animated." |

Skills, stats, name, story and concerns are not slots.

### Pronouns, on the direction A page

A new part, **Pronouns**, sits after Name. The eight-part page becomes nine: Name, Pronouns, People, Calling, Past, The sheet, How they carry themselves, Look, Story.

Suggested chips: **he/him**, **she/her**, **they/them**, plus "Write my own". The player's own words are kept verbatim on the part, like any other player-set part. They do not invent a `{gender_noun}` other than `person`.

The temperament heading follows this part. Until it is set, the heading uses they/their.

| Pronouns | Scale heading (example) |
| --- | --- |
| not yet set | How they carry themselves |
| he/him | How he carries himself |
| she/her | How she carries herself |
| they/them | How they carry themselves |
| the player's own words (example: xe/xem) | How they carry themselves. Their words stay on the Pronouns part; we do not invent a conjugation. |

### People, calling, past

Fixed phrases, one per canon id in `priv/adventures/tin_valley/canon.json`. They describe each people as their own fantasy folk, not as a human with a few added traits. No new canon is introduced; the phrases are visual readings of the existing blurbs. Cues that would lock a stare or a mid-gesture are leanings only: the framing line's held rest wins if they disagree.

**People** (`{people_cue}`)

| id | Phrase |
| --- | --- |
| human | "a human of this world, with a human's height and proportions, a human face and hands, a living lined face, no otherworldly traits" |
| dwarf | "a dwarf of this world: stocky and broad, about the height of a human's chest, a big head and hands, deep-set eyes under a heavy brow, a broad nose, and a long braided beard on a man, or thick braided hair on a woman — not a short human" |
| elf | "an elf of this world: taller and slighter than a human, long of limb, a long fine-boned face, large almond-shaped eyes, slightly pointed ears, skin with no glow or sheen — not a human with tapered ears" |
| gnome | "a gnome of this world: a small adult, reaching only to a human's midriff, a large head for the body, bright wide-set eyes, a generous nose and ears, clever quick-looking hands — an adult, not a human child" |
| half_elf | "a half-elf of this world: a human's height with a slightly lengthened face, larger eyes, and subtly pointed ears, mixing both folk without passing for either" |
| halfling | "a halfling of this world: a small, stocky adult, about half a human's height, a broad round face with laugh lines, large feet, a settled cheerful build — an adult, not a human child" |

**Calling** (`{calling_cue}`)

| id | Phrase |
| --- | --- |
| none | "Plain traveller's clothes, nothing that marks a trade of arms or magic." |
| cleric | "A plain wool collar and a small worn charm on a cord at the neck, the stillness of someone used to listening." |
| druid | "Weather-browned skin, layered wool and leather in earth tones, a feather or twig knotted into the hair." |
| ranger | "A hooded travelling cloak, wind-reddened cheeks, the look of someone who watches distances." |
| thief | "A hood pushed back, a lean face, dark plain clothes that blend in." |
| warrior | "A battered leather or mail collar showing at the neck, a heavy set to the shoulders, wear from use and not from polish." |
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

**Gear** (`{gear_cues}`): a map by inventory item id, only for things that can sit fully inside a three-quarter frame. Anything unmapped is skipped, and raw item names are never put in the prompt. The phrase must keep the item inside the frame, not hanging off an edge. Two entries are known from Elara's pack; the rest need writing: `travel_cloak` → "a travelling cloak, rain-darkened, pinned at the throat"; `hunting_knife` → "a hunting knife sheathed at the belt, fully in the frame".

### OCEAN to cues (1–10, bands)

Adapted from Case's 1–7 sketch (`mapping.md`). A score of 4–7 adds nothing, so a character with middling scores gets a quiet portrait.

| Trait | Low, 1–3 | Middle, 4–7 | High, 8–10 |
| --- | --- | --- | --- |
| **E**xtraversion | "a closed, angled stance, weight on the back foot, one shoulder turned in, the head turned a little away and tilted down a touch, the gaze off to one side, brows faintly drawn, the mouth a straight closed line, a held reserve" | no cue | "an open stance, weight on both feet, shoulders square, head level, a direct even gaze, brows slightly raised and clear, the mouth closed with the corners faintly lifted, a held openness" |
| **A**greeableness | "a set, heavy jaw, a tight pressed mouth, brows low and level, a held sternness" | no cue | "a relaxed jaw, a soft unclenched mouth, brows open and easy, shoulders dropped, a held warmth" |
| **N**euroticism | "a settled, unhurried calm in the eyes, a loose neck, the weight planted, a held stillness" | no cue | "a tight, watchful gaze, a taut neck, shoulders slightly high, a held tension in a still face" |
| **C**onscientiousness | "frayed edges, collar askew, hair and beard left untended, clothes thrown on" | no cue | "neat mends, a straight collar, combed hair or a trimmed beard, an upright, careful bearing" |
| **O**penness | "plain, drab, practical clothes in undyed or faded cloth, nothing decorative" | no cue | "a touch of colour in the clothes and one small odd trinket at the collar; an unusual cut or layering" |

How the sentence is built:

1. Take a cue for every trait outside the middle band (1–3 or 8–10).
2. Keep at most three, in this order: E, A, N, C, O. A stranger reads face and posture first, so those come first.
3. Join them with semicolons as `{ocean_sentence}`. If none qualify, the default calm rest in the slot table is used.
4. Cues stay on face, posture, clothes and grooming. None points at a gesture or at the hands, which must stay in the relaxed rest of the framing line. Face and posture cues (E, A, N) are written before clothing and grooming cues (C, O) in the sentence, which the order above already ensures.
5. **Stronger, but still a held disposition, not a mid-gesture.** In the first test, profiles A and B differed mainly in clothing. E, A and N must be readable on the face (brow, mouth set, gaze) and in the posture (shoulders, head tilt, weight). They stay a still, animatable rest: no smile in motion, no snarl, no flinch, no raised hands. C and O (grooming, wear, colour, cut) apply as written, after the face and posture cues. The parts snapshot keeps the raw scores for a later video prompt.

### The look words filter

The look words are the only free text in the prompt. Before use:

- At most 200 characters (the stored `appearance` is capped at 300), plain text only, with markup, URLs and control characters removed.
- Dropped if it addresses the image maker ("make it", "ignore", "in the style of", "photo of"), names a real person or a brand, or names a child or teen.
- If anything is dropped, the player sees the page's Look line unchanged and one plain note that part of it wasn't used for the portrait. The prompt itself is never shown to the player or editable by them.

### Worked examples (examples, not data)

**Example 1: the dwarf from creation v2.** The page after turn 2 of the v2 doc: Pronouns he/him (the talk on that page already used "he" and "him"), People Dwarf ✒ "dwarven", Calling Warrior ✒ "warhammer warrior", Past Miner ✒ "ex-miner" (the first-line "ex-smith" was replaced). Look is the GM's suggestion from that page. The OCEAN scores are example values read off the doc's word scales: O 4, C 6, E 3, A 3, N 4. E and A are low and are softened so the face stays at rest; C is in the middle, so it adds nothing. Gear: none mapped (the warhammer is in the look words, and must sit fully in the frame).

```text
A stylised 3D film portrait of a man, a dwarf of this world: stocky and broad, about the height of a human's chest, a big head and hands, deep-set eyes under a heavy brow, a broad nose, and a long braided beard on a man, or thick braided hair on a woman — not a short human. An adult, somewhere between thirty and fifty.
A battered leather or mail collar showing at the neck, a heavy set to the shoulders, wear from use and not from polish.
Grey dust worked into the skin and the creases of the face, a squint from long work in the dark, a faded wool cap or cloth wrapped on the head.
Details the player gave, use the ones that show in the frame: a short soot-grey beard, burn scars up both forearms, the warhammer worn across his back.
a closed, angled stance, weight on the back foot, one shoulder turned in, the head turned a little away and tilted down a touch, the gaze off to one side, brows faintly drawn, the mouth a straight closed line, a held reserve; a set, heavy jaw, a tight pressed mouth, brows low and level, a held sternness.
Where the player's details disagree with the cues above, follow the player's details.

Framing: …(fixed block, as in the template)
```

If the player had kept the first-line state (Past "ex-smith", nearest canon Laborer), only two lines change: the past line becomes the laborer phrase ("Work-roughened skin, a sun-darkened neck, patched coarse linen."), and a new line follows it: "The player also said: ex-smith."

The look words mention burn scars on the forearms. In a three-quarter frame those can show, as long as both arms stay inside the edge. The warhammer must too.

**Example 2: Elara (quick start).** From `priv/adventures/tin_valley/characters/elara_voss.json`: race human, OCEAN O 7, C 5, E 6, A 6, N 4, inventory `travel_cloak` and `hunting_knife`. The file has no calling, past, appearance, pronouns or age. This example sets Pronouns to she/her (the concern text uses "herself"), so `{gender_noun}` is `woman`. Every OCEAN score is in the middle band, so no OCEAN cue is added. She gets a quiet, plain master by design.

```text
A stylised 3D film portrait of a woman, a human of this world, with a human's height and proportions, a human face and hands, a living lined face, no otherworldly traits. An adult, somewhere between thirty and fifty.
Plain traveller's clothes, nothing that marks a trade of arms or magic.
a travelling cloak, rain-darkened, pinned at the throat; a hunting knife sheathed at the belt, fully in the frame.
A calm, attentive, neutral rest, looking toward the camera, ready to be animated.
Where the player's details disagree with the cues above, follow the player's details.

Framing: …(fixed block, as in the template)
```

The age phrase is only a style default: the repo says nothing about her age.

## 2. The look

![Mockup at 1280 px (example, placeholder master and crops)](mockup-1280.jpg)

![Mockup at 390 px (example, placeholder master and crops)](mockup-390.jpg)

[`mockup.html`](mockup.html) is the source. The picture is a labelled placeholder. The dashed lines are a framing guide, not an image.

- **Master aspect: 9:16.** Image-to-video always matches the still's aspect ratio; `aspect_ratio` on the video call is ignored (xAI video overview, read 3 Dec 2026). The still's ratio is the video's ratio, so the master has to be one the character can move in. **9:16**, not 16:9: a standing three-quarter figure needs height, modest headroom and a large enough face to crop. 16:9 would shrink the figure into a wide empty room, and the 3:4 face crop would be short of pixels. 3:4 is also on the video list, but it leaves less room to animate. 9:16 also fills a phone; a later clip can use the same 3:4 crop box as the still when it sits on the parchment plate.
- **Request 2k.** The image API offers `1k` (default) and `2k`. A 9:16 2k master (about 1152×2048 if 2k is the long side) leaves a 3:4 face crop of roughly 700–1000 px on the long side, which is enough for the 230 px plate and a sharp seal. A 1k master would make that crop tight. The pricing page now tiers `grok-imagine-image-2.0` by resolution and quality (read 3 Dec 2026); 2k may cost more than 1k. The recorded cost is whatever the response bills, and the call still refuses without a price in config.
- **One image, two crops, master left untouched.** Generate 9:16 once. Store that file unmodified. The plate and the seal are CSS (or pixel) crops of it, never a second generation and never a write back over the master.
- **Framing of the master:** three-quarter length, cropped at mid-thigh — no knees, feet, boots or floor. The head sits in the top third with modest headroom, and the figure fills most of the frame width, so the face is large. Both hands and any gear stay inside the frame. A neutral animatable rest. The 04:53 3D rerun framed the dwarf well, but profiles A and B came out full length, head to boots, with empty floor, which made the face too small for the 3:4 crop and the seal. The framing and Avoid lines were tightened after that.
- **Light:** one warm, low, soft source, a candle or a dusk window. It matches the page's candlelit parchment and keeps the faces moody without glow or backlight, which are the "chosen one" tells.
- **Background:** clean, even, and consistent: dark old plaster or wood, out of focus, no extra furniture and no other people, so a later clip does not have to invent a room.
- **Palette, tied to the Direction C tokens.** Highlights should read near the page's `#f4ead2`, shadows near the ink `#2a2016` rather than black, and midtones in ochre and umber. The rubric `#9b2d20` stays on the seal ring and the gold `#d4b06a` on the button. The hex codes are a visual check for test images and are not put in the prompt, since a model may draw them as text.
- **On the page (all CSS, none in the image):**
  - a thin ink rule (`1px #2a2016`) around a 6 px parchment mat, the "plate", showing the 3:4 crop;
  - a warm grade on the image, starting at `sepia(.16) saturate(.92) contrast(1.02)` (starting values, to tune on real images);
  - a soft inset shadow in the mat colour, so the photo edge melts into the mat;
  - on the seal, the same double rubric ring the initials seal has now.
  - A deckled edge is possible with an SVG filter, but it costs more and is not needed. Skipped.

### Crop rules

The boxes are relative to the face when we can find it. A percentage fallback is used if we cannot, and assumes the framing line was followed. Test images should check both. Clamp every box inside the master; never cut the top of the head.

Let face height be hairline to chin.

**3:4 portrait crop** (the sealed-page plate):

- Preferred, from the face: top is 0.25 face-heights above the hairline; bottom is 1.6 face-heights below the chin (through the shoulders, ending mid-chest); left and right pad equally to make 3:4, never tighter than 0.3 face-heights from the ears; centered on the face.
- Fallback, of the 9:16 master: a window centered horizontally, top edge at 4% of the height, height 48% of the master (the bottom then sits at 52%, mid-chest on a three-quarter figure), width 3/4 of that height.

**1:1 seal crop** (the circle at the top of the sheet):

- Preferred, from the face: a square centered on the face, shifted a little up so the eyes sit on the upper third of the circle; side length about 1.7 face-heights. Hair and both ears in; no hard crop through the crown.
- Fallback, of the 9:16 master: a circle whose diameter is 34% of the master height, centered horizontally, centre at 22% of the way down.

A tap on the circle seal opens the 3:4 plate in a sheet, so the tighter portrait is always one tap away. The full 9:16 master is not shown to the player in this slice, except perhaps later as a "full picture" if we want it; the crops are the play surfaces.

## 3. Where it appears

| Place | Shape | Recommendation |
| --- | --- | --- |
| **Sealed page**, beside the name and opening paragraph | 3:4 crop in the plate, 230 px wide on laptop; centred above the name on a phone | **Yes.** This is where "Commission a portrait" lives. |
| **Top of the character sheet** in play (slice 4) | Circle seal, 72–76 px, from the same master | **Yes.** Reads `definition["portrait_url"]` (the master, cropped in CSS); the initials seal when empty, as for NPCs today. |
| **The Look part** during the talk (creation v2) | The same circle seal in the page header, and a small "Commission a portrait" link under Look | **Yes.** Look is the part the player can see feeding it. |
| The story column, scene plates, NPC portraits, a generated clip | – | **Not in this slice.** Video, NPCs and scenes are a different job. |

## 4. When it is made

**On request, not on Begin.** Reasons:

- Begin is the moment to start playing. The first scene must not wait on an image, and a failed image must not touch it.
- The player may not want one, or may still be changing the Look and Pronouns parts. Auto-generating at Begin spends the money before they have chosen.
- No price is in the repo today, and the day cap is not yet set on prod (section 5). On request, spending is a visible player action that can be counted and refused.

I see no case for auto-generating on Begin.

**The flow:**

- **Available** as soon as People and Calling are on the page, during the talk and after sealing, and later from the character sheet. Pronouns may still be unset; the master then uses `person` and the scale heading stays "How they carry themselves".
- **One master per character.** There is no redo and no "keep the previous". Once a master has been stored, the button goes away. At the published image prices that is one billed image a character, plus any failed attempts that produced no image.
- **Built from, one line** under the plate: "Painted from: he · dwarf · warrior · miner · your look words".
- **Stale line:** if a part changed after the master was made, a quiet line says so ("The page changed since this one was painted"). It never regenerates by itself, and there is no second commission.
- **While it is painting:** the initials seal stays. The button reads "Being painted…" with a thin gold shimmer (static under reduced motion). The page stays usable and "Begin the tale" is not held up. xAI offers a deferred mode (`deferred: true`, then poll) if the request should not hold a connection.
- **If it fails** (timeout, service error, no image back): the initials seal stays, the one portrait is **not** used up, the plain line "The portrait didn't come. It didn't use up your one portrait." and "Try again". No automatic retry, because each try may cost.
- **If moderation holds it back:** the same fallback, and the one portrait is **not** used up, with "The image service held this one back. Try changing your look words. It didn't use up your one portrait." The prompt is never echoed. The xAI response carries a moderation flag (`respect_moderation` in the SDK); the REST field name should be confirmed in the first test run.
- **At the cap, or without a price:** the button is off, with one plain line ("Portraits are resting today"). Same as the GM's "resting" line.

## 5. What video needs

This slice does not generate a clip. It makes one still that image-to-video can take as the first frame, and it stores everything a later call would reuse so the character does not drift.

From the xAI video docs (overview, generation, and image-to-video pages, read 3 Dec 2026):

- The still you pass as `image` becomes the first frame. The output **always matches the still's aspect ratio**; `aspect_ratio` on the video request is ignored. That is why the master is 9:16.
- Duration is 1–15 seconds (default 8). Resolution is 480p, 720p or 1080p (`grok-imagine-video-1.5` does 1080p natively for image-to-video; `1.5-lite` reaches 1080p by upscaling 720p).
- Per-second prices on the models/pricing pages, read 3 Dec 2026: `grok-imagine-video-1.5` is $0.08 / $0.14 / $0.25 at 480p / 720p / 1080p; `1.5-lite` is $0.02 / $0.03 / $0.14; `grok-imagine-video` is $0.05 / $0.07 at 480p / 720p. An 8-second clip at those rates ranges from $0.16 (lite, 480p) to $2.00 (1.5, 1080p). A later video slice needs the same refuse-without-price-and-cap rule; several clips would spend a noticeable share of the $10 day cap.

Keep with the character, for reuse:

1. **The master file, unmodified**, and its aspect (**9:16**). Crops are derived and must not overwrite it.
2. **The exact image prompt** that produced it, and the filled slot values.
3. **A snapshot of the parts used:** pronouns and `{gender_noun}`, people, calling, past, look words (after the filter), gear ids, and the five OCEAN scores, including the raw scores, not only the softened still sentence. A later video prompt can animate a guarded look or a slight smile without commissioning a second still.
4. **Model and parameters:** image model name, aspect 9:16, resolution, quality, the model the response reports, the request id, the cost, the moderation result and the time. There is no seed on the xAI image API, so the stored master is the record.

## 6. What the system has to guarantee

1. **No price, no call.** Add the image model's per-image price to config. `:llm_prices` is per million tokens and has no image model, so an unpriced call sums as $0 and would never trip a cap. The xAI list prices `grok-imagine-image` and `grok-imagine-image-2.0` (the pricing page now also tiers 2.0 by resolution and quality; read 3 Dec 2026). Commissioning must refuse to run if the model has no price, and must prefer the cost billed in the response when there is one.
2. **No day cap, no call.** `AI_CAP_DAY_USD` is "unset = off", and the hobby-mode doc still describes it as unset on prod, at the older value of 5. Fredrik's decision on 3 Dec 2026 is **10**, and Case will set the Fly secret when the Mac is online. Commissioning must refuse when no day cap is set, check `check_spend_caps` before every call, and record the cost as an `ai_calls` row with its own purpose. That check is also the off-switch, so the feature needs no separate flag.
3. **A per-character limit of one stored master.** A failed or moderated attempt that produced no image must not use that limit up. A small per-draft ceiling on those failed or held-back calls still applies, so a stuck button can't loop and spend the day cap.
4. **Prompt slots from structured parts only**, built on the server. Name, story and concerns never enter. The look words go through the filter in section 1, and the player cannot see or edit the prompt. `{gender_noun}` comes only from the Pronouns part, as in the slot table.
5. **Storage:** xAI returns temporary URLs by default, so the image must be downloaded when it arrives (or requested as base64) and stored by us. The old port doc points to Tigris. Store the 9:16 master unmodified; CSS (or a derived crop we also keep) does the 3:4 and the seal.
6. **Kept with the character:** everything in [What video needs](#5-what-video-needs).
7. **Fallback everywhere:** every place that shows a portrait falls back to the initials seal. A missing, deleted or failed portrait must never break a page.

**What the test images should settle** (checks, not tasks):

- Does any text, rune or frame appear? Does the "Avoid:" sentence help, or do the positive lines do it alone?
- Do profiles A and B read apart in the face and posture, not only in the clothes? One test per trait at 1 and at 10 against the same identity, as in Case's A/B pair, checking that the face stays a held, animatable rest.
- Do "chosen one" tells creep in (glow, halo, heroic light) on the warrior and wizard callings?
- Is the figure three-quarter length, cropped at mid-thigh, with no knees, feet, boots or floor visible? Does the head sit in the top third, and is the face large enough for the 3:4 crop and the seal? Are both hands and any gear inside the frame? Do the crop boxes land on the face, using both the face-relative rule and the percentage fallback?
- `grok-imagine-image` against `grok-imagine-image-2.0`, `1k` against `2k`, and `quality` low against medium, with the cost read from each response, and a check that the 3:4 crop from 2k is sharp enough on the plate.
- Do the six peoples read as adults, and as themselves (dwarf, gnome, halfling in particular), not as humans with a few traits?
- Does a 9:16 master hold up as a first frame (clean background, no edge cuts, a neutral rest)?
