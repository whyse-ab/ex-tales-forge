# Portraits: a video-ready master, cropped onto the page

2026-12-03, updated 2026-12-04. Docs only. Slick's design for generated character portraits, after Fredrik: "Now let us start working on the visuals as per our plan. Let's use Grok Imagine to create photo quality images of the character," and later, "Remember to create the images needed to create videos." The first test of six portraits (4 Dec) led him to drop the photo-real wording: "Photo-real made the dwarf look like a human with dwarfish traits, not a fantasy dwarf." After a stylised 3D film rerun, he pointed at a dwarf turnaround and said, 05:01: "this is the way a dwarf looks, take that to Slick so we can get good prompts out of grok imagine." At 05:12 he said the dwarf reference, and three more, are his own (made with Grok Imagine; the original prompt is lost), and they are the style target. The look is now grounded heroic fantasy character art: mature and adult, a realistic anatomical base with painterly detail, hard directional light, and lived-in, rough wear, generated on a mid-grey studio from words only. His four references remain in [`refs/`](refs/) as a look record; they are not used as edit input for portraits.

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

## Decisions (Fredrik, 2026-12-04, 05:01)

Fredrik, 05:01 Europe/Stockholm, relayed by Case, with a stylised 3D game-character turnaround as the dwarf reference. Our 04:53 dwarf was closer, but too cute, too plain and too small in build.

1. **This is the way a dwarf looks.** The people cue must hit that build: a massive barrel chest, very broad shoulders, very short thick legs, huge hands, a big head with a heavy brow, deep-set eyes, a broad nose, and a long thick braided beard with metal rings. Hair colour follows the player if they gave one.
2. **Style moves from a high-end animated feature to a AAA fantasy game-character look:** a stylised but grounded 3D render with detailed, weathered materials (forged metal, leather, cloth), heavy readable silhouettes and rich surface detail. No game or studio is named. The warm, low, one-sided light, the muted palette, the clean background and the 9:16 mid-thigh framing stay. The backdrop is now a clean, even, neutral field, like the reference; what matters is that it stays clean.
3. **Race look and gear are separate.** The people table is body, head, face, hair and beard only. Gear comes only from calling, past and the player's words, never from race. An ex-miner warrior gets worn work leathers, a padded jerkin, a miner's belt and a warhammer, not plate. Pattern on gear (engraved knotwork, tooled leather, embroidered hems) is welcome at the level the past allows, with no readable writing.
4. **Avoid is loosened for patterned gear.** The bans on runes, symbols and pristine armour come out. Readable text, letters, words, numbers, signatures, watermarks, logos, borders and frames stay banned. Cute, chibi, cartoon proportions and toy-like go into Avoid. The anti-chosen-one items and the ban on an epic or heroic pose stay, because the still must be an animatable rest. The mid-thigh feet-and-floor items stay.

## Decisions (Fredrik, 2026-12-04, 05:12)

Fredrik, 05:12 Europe/Stockholm, relayed by Case. He made the 05:01 dwarf reference himself with Grok Imagine on his own account (the original prompt is lost), and sent three more of his own as the style target. All four are his, and may be used.

1. **The four references are Fredrik's own and are usable.** They live in this repo under [`refs/`](refs/). The mage source was a PNG over 1 MB and is stored here as a JPEG under 1 MB, at the same pixel size (768×1152).
2. **The common look**, taken from what is actually in those images: grounded, near-photographic 3D game-character renders, not cartoon; realistic faces with stylised, very detailed worn gear; a neutral mid-grey studio backdrop; soft even light; full-body turnarounds (front, side, back). No game or studio is named. A written reading of the four images is in [The look, from the references](#the-look-from-the-references).
3. **Near-photographic faces** were read, at 05:12, as the target, and the photorealism ban was taken out of Avoid. **Overridden at 05:19:** see [that entry](#decisions-fredrik-2026-12-04-0519). The earlier 04:47 ban on photo-real wording was about dwarves reading as short humans; the race-look row still handles that, and Avoid keeps photorealism out of the image.
4. **Backdrop, Slick's pick (05:12):** generate the master and the turnaround on a neutral mid-grey studio. The mid-grey field stays. The soft even key in this entry is revised at [05:28](#decisions-fredrik-2026-12-04-0528): the still now has a hard directional key, and the CSS candle grade is a light parchment treatment only.
5. **A second, stored-only turnaround sheet** (front, side, back, full body, 16:9) is generated once from the finished master via the edits endpoint, for later video consistency. It is not shown to the player in this slice.

## Decisions (Fredrik, 2026-12-04, 05:19)

Fredrik, 05:19 Europe/Stockholm, relayed by Case, in his own words: "i would very much have fantasy looking characters then photorealistic characters." This overrides the 05:12 reading that near-photographic faces were the target.

1. **Take the gear detail, silhouettes and turnaround layout from his references, but not the near-photographic faces and skin.**
2. **Aim for clearly fantasy-styled characters:** stylised, painterly 3D-game fantasy, with heroic-fantasy proportions per race, still not cute or chibi. They must not read as photo-real people in costume.
3. **Avoid keeps the ban on "photorealism, photographic skin texture", and adds "a real person in costume."** "Not a short human" stays in the dwarf row. Cute, chibi, cartoon proportions and toy-like stay in Avoid.

## Decisions (Fredrik, 2026-12-04, 05:28)

Fredrik, 05:28 Europe/Stockholm, after the fantasy words-only sheet, in his own words: "personality shows! good job. maybe it is the lighting but I get a definite Disney vibe which is not what I am after. More Marvel less DC Comics if you know what I mean."

1. **Personality cues are working.** Keep the OCEAN lines as they are.
2. **Move the style away from an animated-feature look.** No big eyes, no soft rounded features, no glowy cute rendering. Aim for grounded, heroic, adult character art: realistic adult proportions, defined anatomy and musculature, weathered skin with lines and scars, strong bone structure, harder directional key light with real cast shadow and contrast. Still fantasy and painterly-3D, not photo-real.
3. **Prompts name no studio, brand or franchise.** They describe the qualities instead.
4. **Light in the file is now a hard directional key**, with defined cast shadows and a faint cool fill, on the mid-grey studio. The CSS candle grade and vignette stay on the page as a light parchment treatment only, retuned so they do not add a soft warm glow back onto the still.

## Decisions (Fredrik, 2026-12-04, 05:51)

Fredrik, 05:51 Europe/Stockholm, relayed by Case, in his own words: "let's go with words only. they still look too neat."

1. **Portraits are words-only.** No reference-image edits for the commissioned master. [`reference-test.md`](reference-test.md) is parked. It is kept for a possible later turnaround from a finished master (Test 3); Tests 1 and 2 are not the path.
2. **Lived-in and rough, not neat.** A baseline Wear line applies to everyone: grime and road dust, sweat, scuffed leather, frayed, patched and mismatched clothes, unkempt hair, small scars and nicks, slight asymmetry, and a relaxed, unstaged stance that is not symmetrical, still a calm animatable rest. High conscientiousness no longer means neat: it means kept as well as the road allows, still dusty. Low conscientiousness means more disorder.

## Prompt tweak (2026-12-04, 06:04)

After the 05:56 lived-in run (relayed by Case). A and B were more lived-in and their mid-thigh crops held, but hair and beards were still too groomed, and the patches read as a designed costume. The dwarf regressed: legs and boots were back in frame, and he was cuter than the 05:28 dwarf. The Wear stance clause ("weight a little to one side", a calm rest) was the likely pull on a short figure.

1. **Stance moves out of Wear** into the Framing line, as an upper-body pose shown only from the thighs up. A people-line crop overrides any stance or posture wording.
2. **The dwarf crop line is emitted first**, immediately after the opening sentence, using the 05:28 wording, plus "This crop overrides any stance or posture wording below," and "No legs or boots" is repeated at the end. His grim, hard, battle-worn face is restated near the top.
3. **Wear is accumulated, not decorative:** faded and sun-bleached cloth, sweat stains, grime ground in, wear where the body rubs, crude hand-sewn mismatched patches. Hair and beard are matted, windblown, uneven, unwashed. Avoid adds decorative patches, designed costume wear, artfully placed dirt, neatly styled hair, a salon beard, and symmetrical patches.

## Decisions (Fredrik, 2026-12-04, 06:25)

Fredrik, 06:25 Europe/Stockholm, relayed by Case, in his own words: "the faces should be clean even though clothes/gear could be worn and mended. State of repair is somewhat governed by personality as well."

1. **Faces and skin are clean.** No grime, dirt, dust, soot or sweat on the face, hands or skin. Scars, lines, weathering and a lived-in face are character and are wanted. Dust and wear stay only on clothes and gear.
2. **Hair is unstyled, windblown and uneven, but not filthy or matted with dirt.**
3. **The state of repair of clothes and gear is driven by Conscientiousness**, as the single main lever. High C (8–10): well mended, neat even patches, cared-for oiled leather, sharpened, maintained gear, worn but looked after. Middle C (4–7): ordinary wear and some mending. Low C (1–3): frayed, torn, unrepaired, missing buckles, neglected gear. The baseline line is renamed **Clothes and gear** and is neutral: worn by use; its state of repair follows the character. C always supplies the repair state, including in the middle band (an exception to "4–7 adds nothing", which still holds for E, A, N and O).
4. **No Openness nudge on repair.** Openness already has its own taste cue (colour, cut, a small trinket). A second O lever on old-versus-found gear would fight both that cue and C, and could invent items not in the parts, so it is skipped.
5. **Avoid** adds a dirty or grimy face, dirt or soot on the skin, sweat on the face, and filthy hair. "Clean" in Avoid is narrowed so it applies to unused clothes and gear, not to the face.

## Prompt tweak (Case / Fredrik, 2026-12-04, 08:01)

After the clean-faces run (relayed by Case). The Conscientiousness lever worked, but profiles A and B still showed dirt or blood smears on the face. A separate idea — looser prompt framing, with the tight crop left to code — is on hold until Fredrik agrees, and is not in this change.

1. **The full clean-face clause sits immediately after the Race look / people line**, so it is read early: "Face and hands washed clean: no dirt, grime, soot, blood, smears, sweat or war paint on the face, hands or skin. Scars, lines and weathering are character and are wanted." The fixed block keeps only a short echo: "Face and hands remain washed clean, with no blood, smears or war paint."
2. **Battle-worn wording reads as old scars, not fresh wounds.** Player words are kept. Where battle words appear (a battle-worn face, ferocious in battle, a scarred nose), the prompt adds "old healed scars, no fresh wounds."
3. **Avoid** adds blood, smears or war paint on the face, fresh wounds, cuts, and bruises.

## In short

1. **One prompt template** builds the prompt only from the character's structured parts: pronouns (`{gender_noun}`), a race-look slot from people, gear from calling, past and inventory, five OCEAN scales (bands 1–3 / 4–7 / 8–10, with a strong held disposition in the face and posture so two profiles can be told apart, still a rest that can be animated), plus the player's look words, filtered.
2. **Look:** grounded heroic fantasy character art, mature and adult, a clean face, clothes and gear worn by use, **9:16**, a waist-up to mid-thigh character portrait (a dwarf is framed from the top of the head to just below the belt), with modest headroom and the figure filling the frame, on a mid-grey studio with a hard directional key and real contrast. The sealed-page plate is a **3:4** crop; the seal is a circle crop. Both come from the same file. A light parchment grade, vignette, ink rule and mat are done in CSS, retuned so they do not relight the still.
3. **Where:** the sealed page, the top of the character sheet, and the Look part during the talk. Nowhere else for now. The turnaround is stored only, not shown in this slice.
4. **When:** on request, not on Begin. One master per character, then one stored turnaround generated from that master. The initials seal is the fallback at every step.
5. **Cost guard:** the xAI price list shows per-image prices for `grok-imagine-image` and `grok-imagine-image-2.0`, now also tiered by resolution on the pricing page (docs.x.ai, read 3 Dec 2026). The repo prices no image model, so commissioning must refuse to run without a price and without a day cap. The decided day cap is **$10**. A words-only 2K medium master is about **$0.08**; the turnaround edit is about **$0.09**; both together about **$0.17** a character.
6. **Video is later.** This slice stores the master, a 16:9 turnaround, and what video will need. It does not generate a clip.

## 1. The prompt template

### How it is built

- **Slots come from structured parts only.** The character's name, story, concerns and every other free text never go in. The one exception is the look words, which pass the filter below.
- **Race look and gear stay separate.** `{people_cue}` is body, head, face, hair and beard only, from the people table. Clothes, armour and weapons come only from calling, past, inventory and the player's words, never from race. If the player's words went outside canon ("ex-smith" next to Miner, "warhammer" as a weapon), the nearest canon id still supplies the defaults and the player's own visual words are added after them, verbatim. Where the two disagree, the player's words win.
- **Player words beat OCEAN cues, which beat defaults.** The prompt says so in one sentence.
- **Always an adult.** The template says "An adult". Look words that name a child or teen (child, kid, boy, girl, teen, baby and the like) are dropped, and the player is told.
- **`{gender_noun}` comes from the Pronouns part**, not from a guess: he/him → `man`, she/her → `woman`, they/them, unset, or the player's own words → `person`.
- **No negative-prompt field.** The xAI image page lists no `negative_prompt` and no seed (read 3 Dec 2026). So the exclusions are an "Avoid:" sentence plus positive twins in the style lines ("grounded heroic fantasy character art", "mature and adult", "sculpted hard planes", "defined musculature", "weathered skin", "matte surfaces", "a neutral rest that can be animated"). The Avoid line is kept; patterned gear is allowed, readable writing is not. Photorealism, photographic skin texture, a real person in costume, big eyes, soft rounded features, glowing soft rendering, subsurface glow, and an animated-feature look stay in Avoid. "Not a short human" stays on the dwarf row. Prompts name no studio, brand or franchise.

### The template (fixed text, `{slots}`, `[optional parts]`)

An optional part is dropped, brackets included, when its slot is empty.

```text
A grounded, heroic, adult fantasy character portrait of a {gender_noun}. An adult, {age_phrase}.
Race look: {people_cue}
Face and hands washed clean: no dirt, grime, soot, blood, smears, sweat or war paint on the face, hands or skin. Scars, lines and weathering are character and are wanted.
{calling_cue}
[{past_cue}]
[The player also said: {past_words}.]
[Details the player gave, use the ones that show in the frame: {look_words}.]
[{gear_cues}.]
{ocean_sentence}
Where the player's details disagree with the cues above, follow the player's details.

Framing: a 9:16 video-ready master, a waist-up to mid-thigh character portrait. The bottom edge of the frame crosses the thighs, above the knees. No knees, shins, feet or floor in frame. If a people line sets a tighter crop (for a dwarf, from the top of the head to just below the belt), follow that crop; the people-line crop overrides any stance or posture wording. The head sits in the top third with modest headroom. The figure fills most of the frame width, so the face is large. Both hands and any gear sit inside the frame, not cut by any edge. A relaxed, unstaged upper-body stance, shown only from the thighs up: shoulders not level, torso turned slightly, weight shifted; arms relaxed at the sides or one hand lightly at the belt; mouth closed, unglowing eyes of a natural adult size, a neutral rest that can be animated. Do not crop at the wrists, the weapon tips, or the top of the head.
Light: a single hard directional key light from high to one side, defined cast shadows across the face and gear, a faint cool fill, real contrast, on a mid-grey studio backdrop. Not soft even light, not candlelight, and not a glowing wrap.
Surface: grounded heroic fantasy character art, mature and adult; a realistic anatomical base with painterly detail, sculpted hard planes, defined musculature, weathered skin with lines and scars, strong bone structure, matte surfaces, and heroic-fantasy proportions for the folk. Very detailed clothes and gear — cloth weave, leather grain, scuffs, tooled or engraved patterns. Heavy, readable silhouettes. Not a cartoon, not cute or chibi, not an animated-feature look, and not a photograph of a real person in costume. A seamless mid-grey studio backdrop, even, uncluttered, with no furniture and no visible floor plane. Muted, naturalistic colour on the figure: earth greens, rust browns, iron greys, cream and umber, no neon, no pure black.
Face: face and hands remain washed clean, with no blood, smears or war paint.
Hair: unstyled, windblown, uneven hair and beard, flyaway strands, unevenly cut, not filthy, not matted with dirt.
Clothes and gear: worn by use; its state of repair follows the character. Dust and wear belong on clothes and gear only, never on the face or skin.
Spirit: grounded heroic fantasy character art, mature and adult, quiet and understated. A still first frame, ready to be animated.
Avoid: photorealism, photographic skin texture, a real person in costume; cute, chibi, cartoon proportions, toy-like, a round button or bulb nose, chubby, a rounded small body, a doll; big eyes, large irises, soft rounded features, baby face, smooth plastic skin, glowing soft rendering, subsurface glow, an animated-feature look, a cartoon; pristine or freshly made costume, a tidy unused look to clothes or gear, symmetrical pose, polished, spotless unused gear, perfectly groomed or salon-styled hair or beard, new-looking gear, decorative patches, designed costume wear, artfully placed dirt, neatly styled hair, a salon beard, symmetrical patches, a dirty or grimy face, dirt or soot on the skin, sweat on the face, filthy hair, blood, smears or war paint on the face, fresh wounds, cuts, bruises; any readable text, letters, words, numbers, signatures, watermarks, logos, borders or frames (engraved patterns are fine; no readable writing); glowing eyes, halos, magic effects or auras, heroic backlight, lens flare, an aura of destiny; an epic or heroic pose; costume-shop props, a glossy plastic finish; other people; feet, boots, knees, shins, visible floor, a full-length figure, empty space below the figure; hands, weapons or the head cut by the frame edge; a wide or clenched gesture that locks the pose.
```

### Slots

| Slot | Comes from | Default when empty |
| --- | --- | --- |
| `{gender_noun}` | The Pronouns part: he/him → man, she/her → woman, they/them or the player's own words → person | "person" |
| `{people_cue}` | People canon id, race look only (body, head, face, hair, beard), table below | none (People is required to commission) |
| `{age_phrase}` | Fixed default; dropped if the look words state an adult age | "somewhere between thirty and fifty" |
| `{calling_cue}` | Calling canon id, gear and kit only, table below | "none" row |
| `{past_cue}` | Past canon id, gear and lived-in wear from the occupation, table below | sentence dropped |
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

Fixed phrases, one per canon id in `priv/adventures/tin_valley/canon.json`. The people table is **race look only**: body, head, face, hair and beard. No clothes, armour or weapons live here. They describe each people as their own fantasy folk, not as a human with a few added traits, and not cute or small in build. No new canon is introduced; the phrases are visual readings of the existing blurbs and, for the dwarf, of Fredrik's 05:01 reference (a build, not a costume), now known to be his own. Cues that would lock a stare or a mid-gesture are leanings only: the framing line's held rest wins if they disagree.

**People** (`{people_cue}`), race look

| id | Phrase |
| --- | --- |
| human | "a human of this world, with a human's height and proportions, a human skull and hands, a living lined face, no otherworldly traits — adult human proportions, not stylised toward another folk" |
| dwarf | "a grim, hard, battle-worn face, old healed scars, no fresh wounds, deep lines, a heavy scowl, small hard eyes under the brow, a broken and scarred broad nose; a broad, heavily muscled barrel chest, very broad shoulders, thick arms like a smith's, a thick neck, huge hands, a big head with a heavy brow; a long thick braided beard with metal rings on a man, or thick braided hair on a woman, in the hair colour the player gives if they gave one; an imposing presence — not a short human, not cute, not a doll, not chubby, not a rounded small body, not a bulb or button nose, not small in build." The filled prompt emits the dwarf crop line first, immediately after the opening sentence: "Framing for this dwarf: framed from the top of the head to just below the belt; the figure fills the frame from edge to edge, so the frame is filled by his chest, arms and beard. No legs, knees, shins, boots or floor. This crop overrides any stance or posture wording below." It also repeats "No legs or boots." at the end. Very short thick legs belong only on the full-body turnaround, not in this crop. |
| elf | "an elf of this world: taller and slighter than a human, long of limb, a long fine-boned face, large almond-shaped eyes, slightly pointed ears, skin with no glow or sheen, a long fine-haired head unless the look words say otherwise — a distinct elongated silhouette, not a human with tapered ears" |
| gnome | "a gnome of this world: a small adult, reaching only to a human's midriff, a large head for the body, bright wide-set eyes, a generous nose and ears, clever quick-looking hands — an adult with a distinct folk silhouette, not a human child and not chibi" |
| half_elf | "a half-elf of this world: a human's height with a slightly lengthened face, larger eyes, and subtly pointed ears, mixing both folk without passing for either" |
| halfling | "a halfling of this world: a small, stocky adult, about half a human's height, a broad round face with laugh lines, a settled cheerful build — an adult, not a human child and not cute-proportioned" |

**Calling** (`{calling_cue}`), gear and kit only

| id | Phrase |
| --- | --- |
| none | "Plain traveller's clothes gone road-worn, nothing that marks a trade of arms or magic: patched and mismatched cloth, scuffed leather, not costume-new." |
| cleric | "A plain wool robe or collar, threadbare at the cuffs, and a small worn charm on a cord at the neck. Cloth may carry a simple embroidered hem, faded, with no readable writing." |
| druid | "Layered wool and leather in earth tones, mud-stained, a feather or twig knotted at the collar or into the hair. Tooled leather, scuffed, not polished." |
| ranger | "A hooded travelling cloak, weather-stained and frayed at the hem, a leather belt and kit gone dark with use, wear from the road." |
| thief | "A hood pushed back, dark plain clothes that blend in, close-fitting leather worn smooth and dull, no shine." |
| warrior | "Worn work or fighting leathers, a padded jerkin with a split or patched seam, wear from use and not from polish. A weapon from the player's words, fully in the frame, the haft or scabbard nicked. Tooled leather or a simple engraved buckle is fine. Not parade plate unless the past is noble or the player asked for it." |
| wizard | "A worn high-collared coat, cuffs shiny with use, over a plain shirt gone soft; no pointed hat. Cloth may have a simple embroidered hem, faded, with no readable writing." |

**Past** (`{past_cue}`), gear and lived-in wear from the occupation

| id | Phrase |
| --- | --- |
| laborer | "Coarse linen, a plain work belt, work-roughened skin and a sun-darkened neck." |
| innkeep | "A stained apron, serviceable wool gone soft, not freshly laundered." |
| barkeep | "Rolled sleeves, a stained rag at the belt, practical cloth with spills worked in." |
| merchant | "Good wool gone travel-worn, a once-good collar gone soft, dust on the shoulders." |
| guard | "A padded collar or jack, rubbed and darkened at the edges, the kit of someone used to long watches." |
| soldier | "Old campaign wear, a faded strip of cloth at the shoulder." |
| hunter | "A hood trimmed with worn fur, a leather cord with a small bone toggle, wind-chapped skin, mud at the cuffs." |
| miner | "Grey rock dust on the clothes and gear only, a squint from long work in the dark; a faded wool cap or cloth wrapped on the head, a miner's belt. If a tool or weapon is in the frame, its haft is chipped. Tooled or simply engraved leather is fine. No dust or sweat on the face, hands or skin." |
| priest | "A plain undyed collar or robe, threadbare at the hem, dust at the cuffs." |
| scholar | "A worn coat with ink on the cuffs and a frayed lining, pale from indoors." |
| thief | "Plain clothes made to blend in, seams worn, nothing new." |
| noble | "Fine cloth gone shabby with travel, a remnant of faded embroidery, not new court dress." |

No signature scars, stumps or unique marks come from these tables. Those are the player's to write, in the look words. Generic scars, lines and a lived-in face come from the Face line, as character, not as dirt. Signature scars, stumps and unique marks stay the player's to write.

**Gear** (`{gear_cues}`): a map by inventory item id, only for things that can sit fully inside a three-quarter frame. Anything unmapped is skipped, and raw item names are never put in the prompt. The phrase must keep the item inside the frame, not hanging off an edge. Two entries are known from Elara's pack; the rest need writing: `travel_cloak` → "a travelling cloak, rain-darkened, pinned at the throat"; `hunting_knife` → "a hunting knife sheathed at the belt, the leather worn, fully in the frame".

### OCEAN to cues (1–10, bands)

Adapted from Case's 1–7 sketch (`mapping.md`). For E, A, N and O, a score of 4–7 adds nothing, so a character with middling scores gets a quiet face. **C is the exception:** it always supplies the state of repair of clothes and gear, including in the middle band.

| Trait | Low, 1–3 | Middle, 4–7 | High, 8–10 |
| --- | --- | --- | --- |
| **E**xtraversion | "a closed upper-body stance, the torso angled away, one shoulder turned in, the head turned a little away and tilted down a touch, the gaze off to one side, brows faintly drawn, the mouth a straight closed line, a held reserve" | no cue | "an open stance, chest open, a direct even gaze, brows slightly raised and clear, the mouth closed with the corners faintly lifted, a held openness" |
| **A**greeableness | "a set, heavy jaw, a tight pressed mouth, brows low and level, a held sternness" | no cue | "a relaxed jaw, a soft unclenched mouth, brows open and easy, shoulders dropped, a held warmth" |
| **N**euroticism | "a settled, unhurried calm in the eyes, a loose neck, a held stillness" | no cue | "a tight, watchful gaze, a taut neck, shoulders slightly high, a held tension in a still face" |
| **C**onscientiousness | "frayed, torn, unrepaired clothes and gear, missing buckles, neglected gear" | "ordinary wear and some mending" | "well mended, neat even patches, cared-for oiled leather, sharpened, maintained gear, worn but looked after" |
| **O**penness | "plain, drab, practical clothes in undyed or faded cloth, nothing decorative" | no cue | "a touch of colour in the clothes and one small odd trinket at the collar; an unusual cut or layering" |

How the sentence is built:

1. Take a cue for every E, A, N or O trait outside the middle band (1–3 or 8–10). Always take the C cue, including the middle band.
2. Keep at most three face and posture cues, in this order: E, A, N. Then always append C (repair of clothes and gear). Then O, if it is outside the middle band. C is not counted against the three, so a character with strong E, A and N still gets a repair state. A stranger reads face and posture first, so those come first.
3. Join them with semicolons as `{ocean_sentence}`. If no E, A or N cue qualifies, the default calm rest in the slot table is used, and C is still added.
4. Face and posture cues (E, A, N) stay on the face and upper body. C is only the state of repair of clothes and gear, never dirt on the face or a hair style. O, when it appears, is taste (colour, cut, a small trinket), not repair, and must not invent items that are not in the parts. None of the cues points at a gesture or at the hands, which must stay in the relaxed rest of the framing line.
5. **Stronger, but still a held disposition, not a mid-gesture.** In the first test, profiles A and B differed mainly in clothing. E, A and N must be readable on the face (brow, mouth set, gaze) and in the posture (shoulders, chest, head, arms). They stay a still, animatable rest: no smile in motion, no snarl, no flinch, no raised hands. Posture cues are written in upper-body terms only: no "feet", "planted", "weight on", or a whole-body "angled stance". In the 05:06 words-only run, profile A still came out full length with boots visible; "weight on both feet" and "the weight planted" in that prompt were the likely pull, and they are gone. In the 05:23 fantasy run, A was framed right, but B was cut at the shins; "a closed, angled stance" was converted to "a closed upper-body stance, the torso angled away, one shoulder turned in", and the expression was kept. C always follows the face and posture cues, as the state of repair. Expression cues are not a reason to dirty the face or to tidy or square the stance. The parts snapshot keeps the raw scores for a later video prompt.

### The look words filter

The look words are the only free text in the prompt. Before use:

- At most 200 characters (the stored `appearance` is capped at 300), plain text only, with markup, URLs and control characters removed.
- Dropped if it addresses the image maker ("make it", "ignore", "in the style of", "photo of"), names a real person or a brand, or names a child or teen.
- If anything is dropped, the player sees the page's Look line unchanged and one plain note that part of it wasn't used for the portrait. The prompt itself is never shown to the player or editable by them.

### Worked examples (examples, not data)

**Example 1: the dwarf from creation v2.** The page after turn 2 of the v2 doc: Pronouns he/him (the talk on that page already used "he" and "him"), People Dwarf ✒ "dwarven", Calling Warrior ✒ "warhammer warrior", Past Miner ✒ "ex-miner" (the first-line "ex-smith" was replaced). Look is the GM's suggestion from that page. The OCEAN scores are example values read off the doc's word scales: O 4, C 6, E 3, A 3, N 4. E and A are low and are softened so the face stays at rest; C is in the middle, so it adds the middle repair cue: ordinary wear and some mending. Gear: none mapped (the warhammer is in the look words, and must sit fully in the frame).

```text
A grounded, heroic, adult fantasy character portrait of a man. An adult, somewhere between thirty and fifty.
Framing for this dwarf: framed from the top of the head to just below the belt; the figure fills the frame from edge to edge, so the frame is filled by his chest, arms and beard. No legs, knees, shins, boots or floor. This crop overrides any stance or posture wording below.
Race look: a dwarf of this world: a grim, hard, battle-worn face, old healed scars, no fresh wounds, deep lines, a heavy scowl, small hard eyes under the brow, a broken and scarred broad nose; a broad, heavily muscled barrel chest, very broad shoulders, thick arms like a smith's, a thick neck, huge hands, a big head with a heavy brow; a long thick braided beard with metal rings on a man, or thick braided hair on a woman, in the hair colour the player gives if they gave one; an imposing presence — not a short human, not cute, not a doll, not chubby, not a rounded small body, not a bulb or button nose, not small in build.
Face and hands washed clean: no dirt, grime, soot, blood, smears, sweat or war paint on the face, hands or skin. Scars, lines and weathering are character and are wanted.
Worn work leathers and a padded jerkin, a miner's belt, a warhammer fully in the frame with a chipped haft, tooled leather and simple engraved patterns at a working man's level, scuffs and dust on the clothes and gear only, no plate armour.
Grey rock dust on the clothes and gear only, a squint from long work in the dark; a faded wool cap or cloth wrapped on the head.
Details the player gave, use the ones that show in the frame: a short soot-grey beard, burn scars up both forearms, old healed scars, no fresh wounds, the warhammer worn across his back.
a closed upper-body stance, the torso angled away, one shoulder turned in, the head turned a little away and tilted down a touch, the gaze off to one side, brows faintly drawn, the mouth a straight closed line, a held reserve; a set, heavy jaw, a tight pressed mouth, brows low and level, a held sternness.
ordinary wear and some mending.
Where the player's details disagree with the cues above, follow the player's details.
No legs or boots.

Framing: …(fixed block, as in the template)
```

If the player had kept the first-line state (Past "ex-smith", nearest canon Laborer), only two lines change: the past line becomes the laborer phrase ("Work-roughened skin, a sun-darkened neck, coarse linen."), and a new line follows it: "The player also said: ex-smith."

The look words mention burn scars on the forearms. In a three-quarter frame those can show, as long as both arms stay inside the edge. The warhammer must too.

**Example 2: Elara (quick start).** From `priv/adventures/tin_valley/characters/elara_voss.json`: race human, OCEAN O 7, C 5, E 6, A 6, N 4, inventory `travel_cloak` and `hunting_knife`. The file has no calling, past, appearance, pronouns or age. This example sets Pronouns to she/her (the concern text uses "herself"), so `{gender_noun}` is `woman`. Every OCEAN score is in the middle band, so no OCEAN cue is added. She gets a quiet, plain master by design.

```text
A grounded, heroic, adult fantasy character portrait of a woman. An adult, somewhere between thirty and fifty.
Race look: a human of this world, with a human's height and proportions, a human skull and hands, a living lined face, no otherworldly traits — adult human proportions, not stylised toward another folk.
Face and hands washed clean: no dirt, grime, soot, blood, smears, sweat or war paint on the face, hands or skin. Scars, lines and weathering are character and are wanted.
Plain traveller's clothes gone road-worn, nothing that marks a trade of arms or magic: patched and mismatched cloth, scuffed leather, not costume-new.
a travelling cloak, rain-darkened, frayed at the hem, pinned at the throat; a hunting knife sheathed at the belt, the leather worn, fully in the frame.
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
- **Framing of the master:** a waist-up to mid-thigh character portrait. The bottom edge of the frame crosses the thighs, above the knees. No knees, shins, feet or floor in frame. A dwarf is framed in body-part terms, from the top of the head to just below the belt, filling the frame with chest, arms and beard: a short figure plus a "three-quarter length" cue tends to make the model show the whole short body, so relative-height words like "very short legs" stay off the master and belong only on the turnaround. The head sits in the top third with modest headroom, and the figure fills most of the frame width, so the face is large. Both hands and any gear stay inside the frame. A neutral animatable rest. The 04:53 3D rerun framed the dwarf well, but A and B came out full length. The 05:06 words-only run still showed boots on A (B was good); stance words that named feet were taken out. The 05:23 fantasy run framed A right, but the dwarf was still full-length with boots and a cute, bulb-nosed build, and B was cut at the shins. The dwarf body, the general framing line, and B's posture wording were tightened after that. The 05:56 lived-in run held A's and B's crops, but the dwarf came back full-length with boots; the Wear stance clause ("weight a little to one side", a calm rest) was the likely pull. That stance now lives in the Framing line as an upper-body pose shown only from the thighs up, and the dwarf crop line is emitted first and overrides it.
- **Light, in the file:** a single hard directional key from high to one side, defined cast shadows across the face and gear, a faint cool fill, real contrast, on the mid-grey studio. Not soft even light, not candlelight, and not a glowing wrap. The 05:23 sheet's personality read clearly, but the soft even key gave an animated-feature vibe Fredrik does not want. The still now carries its own contrast. The turnaround uses the same key on every view, with enough cool fill that the far side stays readable.
- **Background, in the file:** a seamless mid-grey studio backdrop, even, uncluttered, with no furniture and no visible floor plane, so a later clip does not have to invent a room, a cut-out is clean, and the CSS parchment treatment can sit around the crop.
- **Palette, in the file:** muted, naturalistic colour on the figure (earth greens, rust browns, iron greys, cream and umber). After the CSS grade, highlights should read near the page's `#f4ead2`, shadows near the ink `#2a2016` rather than black. The rubric `#9b2d20` stays on the seal ring and the gold `#d4b06a` on the button. The hex codes are a visual check for the graded page and are not put in the prompt, since a model may draw them as text.
- **On the page (all CSS, none in the image):**
  - a thin ink rule (`1px #2a2016`) around a 6 px parchment mat, the "plate", showing the 3:4 crop;
  - a light parchment grade and a soft vignette into the mat, starting at `sepia(.08) saturate(.95) contrast(1.0)` (starting values, to retune on the hard-lit stills). This is only so the crop sits on the page. It must not relight the image or add a soft warm glow; if the grade starts to feel like candlelight on the figure, turn it down.
  - a soft inset shadow in the mat colour, so the image edge melts into the mat;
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
- **One master per character.** There is no redo and no "keep the previous". Once a master has been stored, the button goes away. A 16:9 turnaround is then generated once from that master and stored with it; it is not a second commission and is not shown to the player in this slice. At the published 2K medium prices that is about **$0.08** for a words-only master and about **$0.09** for the turnaround edit (**about $0.17** a character), plus any failed attempts that produced no image.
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
2. **A 16:9 turnaround sheet**, generated once from that master on `POST /v1/images/edits`, stored only, not shown to the player in this slice. See [The turnaround](#the-turnaround).
3. **The exact image prompt** that produced the master, the turnaround prompt, and the filled slot values.
4. **A snapshot of the parts used:** pronouns and `{gender_noun}`, people, calling, past, look words (after the filter), gear ids, and the five OCEAN scores, including the raw scores, not only the softened still sentence. A later video prompt can animate a guarded look or a slight smile without commissioning a second still.
5. **Model and parameters:** image model name, aspect (9:16 for the master, 16:9 for the turnaround), resolution, quality, the model the response reports, the request id, the cost, the moderation result and the time. There is no seed on the xAI image API, so the stored files are the record.

### The turnaround

The commissioned image the player sees (as crops) is still the single 9:16 mid-thigh master. In this slice we also generate, once the master is stored, a separate **per-character turnaround sheet**: front, right side and back, full body, on the same mid-grey studio with the same even light, of the same person and gear.

- **Aspect: 16:9.** Three standing figures in a row fit that ratio (each column is close to 9:16). 16:9 is on the xAI image list. 21:9 would leave more gap but, at a 2K long side, a shorter sheet and smaller figures. The turnaround is not a video frame, so it does not have to match the master's ratio.
- **How:** `POST /v1/images/edits` with the finished 9:16 master as the only input, `aspect_ratio: "16:9"`, `resolution: "2k"`, `quality: "medium"`, and the turnaround prompt below as the whole `prompt`. Do not append the master's Framing or Avoid lines: those ban a full-length figure, feet and boots, which this sheet needs.
- **When and where:** automatically, after a successful master, in this slice. Stored with the character for later video consistency (references or pinned frames). Not shown on the sealed page, the sheet or the Look part. If the turnaround call fails, the master still stands; the initials seal is not involved, and a later retry of the turnaround only is allowed.
- **Cost:** **$0.01** for the input master plus the output, about **$0.09** at 2K medium, read from the response. Together with a words-only master, about **$0.17** a character, well inside the $10 day cap (roughly fifty such characters in a day if every commission took both calls).

**The turnaround prompt** (verbatim; this is the whole request, plus the master as `image`):

```text
A character turnaround sheet of the same person as the input image: identical face, body, hair, clothes and gear.

Layout: one wide 16:9 sheet, three full-body views in a row, left to right: front, right side, back. Each figure stands at the same scale, evenly spaced, with a gap of clear grey between them. No fourth view, no portrait crop, no text, no labels, no frames, no mid-thigh crop.

Framing: full body, head to boots, modest space above the head and below the feet, the figures filling most of the sheet height. Every hand, weapon and the head of each figure stays inside the frame. Full-body folk proportions apply on this sheet only: a dwarf has very short thick legs under a massive barrel chest and huge hands; a human has ordinary human leg length. Keep the face, kit and identity of the input.

Light: a single hard directional key light from high to one side, the same on every view, defined cast shadows across the face and gear, a faint cool fill so the far side stays readable, real contrast, on a mid-grey studio backdrop. Not soft even light, not candlelight, and not a glowing wrap.

Surface: the same grounded heroic fantasy character art as the input: mature and adult, a realistic anatomical base with painterly detail, sculpted hard planes, defined musculature, weathered skin, strong bone structure, matte surfaces, heroic-fantasy proportions, very detailed clothes and gear. A seamless mid-grey studio backdrop, even, uncluttered, with no furniture. A defined contact shadow under each figure is fine.

Face: face and hands washed clean, matching the input — no dirt, grime, soot, blood, smears, sweat or war paint on the face, hands or skin. Scars, lines and weathering are kept; no fresh wounds.
Hair: unstyled, windblown, uneven hair and beard as in the input, not filthy, not matted with dirt, not styled or cleaned up.
Clothes and gear: the same clothes, gear and state of repair as the input, worn by use — not cleaned up, not made neater, not dirtied, not decorative, not a designed costume. Dust and wear stay on clothes and gear only.

Spirit: a clean reference turnaround for later animation, grounded heroic fantasy, mature and adult, quiet and understated, not a poster, not an animated-feature look, and not a photograph of a real person in costume.

Avoid: photorealism, photographic skin texture, a real person in costume; cute, chibi, cartoon proportions, toy-like, a round button or bulb nose, chubby, a rounded small body, a doll; big eyes, large irises, soft rounded features, baby face, smooth plastic skin, glowing soft rendering, subsurface glow, an animated-feature look, a cartoon; pristine or freshly made costume, a tidy unused look to clothes or gear, symmetrical pose, polished, spotless unused gear, perfectly groomed or salon-styled hair or beard, new-looking gear, decorative patches, designed costume wear, artfully placed dirt, neatly styled hair, a salon beard, symmetrical patches, a dirty or grimy face, dirt or soot on the skin, sweat on the face, filthy hair, blood, smears or war paint on the face, fresh wounds, cuts, bruises; any readable text, letters, words, numbers, signatures, watermarks, logos, borders, frames or view labels (engraved patterns are fine; no readable writing); glowing eyes, halos, magic effects or auras, heroic backlight, lens flare, an aura of destiny; an epic or heroic pose; costume-shop props, a glossy plastic finish; other people, a fourth figure, a cropped or mid-thigh figure; hands, weapons or the head cut by the frame edge; a wide or clenched gesture that locks the pose; changing the face, body, hair, clothes or gear from the input.
```

## 6. Reference images (research, 4 Dec 2026)

Grok Imagine can take an input image, but only as an **edit**, not on the text-to-image endpoint.

- **Endpoint:** `POST https://api.x.ai/v1/images/edits`. The generate endpoint, `POST https://api.x.ai/v1/images/generations`, is text only.
- **Model:** `grok-imagine-image-2.0`. The editing and multi-image pages, and the style-transfer note, are written for this model.
- **Input:** one image as `image: { "url": "…", "type": "image_url" }`, or two to five as `images: [ { "type": "image_url", "url": "…" }, … ]`. Each source can be a public URL, a base64 data URI, or a Files API `file_id`, and kinds can be mixed. Multi-image edits are described as combining subjects, transferring styles, and composing scenes. ([Image editing](https://docs.x.ai/developers/model-capabilities/images/editing), [Multi-image editing](https://docs.x.ai/developers/model-capabilities/images/multi-image-editing), both read 4 Dec 2026; pages last updated mid-to-late November 2026.)
- **Params that matter here:** set `aspect_ratio` explicitly (otherwise the output follows the first input). Use `9:16` for a master restage from a reference, and `16:9` for a turnaround from a master, plus `resolution` (`1k` or `2k`) and `quality` (`low`, `medium`, or `auto`). `auto` currently serves **medium** on edits and **low** on generation ([prompting guide](https://docs.x.ai/developers/model-capabilities/images/prompting-guide), read 4 Dec 2026).
- **Price:** image edits are billed for **each input image and the output** ([Image & video overview](https://docs.x.ai/developers/model-capabilities/imagine), read 4 Dec 2026). The [model page](https://docs.x.ai/developers/models/grok-imagine-image-2.0) and the [quality-migration note](https://docs.x.ai/developers/migration/imagine-image-quality-nov-2) (read 4 Dec 2026) give **$0.01 per input image**, plus output at 1K low $0.04, 2K low $0.06, 1K medium $0.06, 2K medium $0.08 (and 1.5K in between). A 2K medium edit with one reference is about **$0.09**; with two, about **$0.10**; 2K low with one is about **$0.07**. The simple [pricing page](https://docs.x.ai/developers/pricing) still lists `grok-imagine-image-2.0` as $0.04 / image and `grok-imagine-image` as $0.02 / image, without the input-image line, so prefer the cost billed in the response. The unpriced-call rule still applies.
- **Caveat:** the prompting guide says to use edits when a picture already has the right subject and layout, and that a full new prompt can restage the scene. A style-reference test must restage (one new mid-thigh portrait, not a copy of a turnaround sheet), so the prompt must say the input is a style and rendering reference only, and must not copy the reference's character, gear or multi-view layout. A dwarf reference may also inform the proportions. A turnaround from a finished master is the other case: keep the character and gear, change only the layout and the framing.

**Licence (settled, 05:12).** Fredrik made all four references himself with Grok Imagine on his own account. They are his, and may be used. They are in this repo under [`refs/`](refs/):

- [`refs/fredrik-dwarf-reference.jpg`](refs/fredrik-dwarf-reference.jpg) (261 KB, 768×1152)
- [`refs/fredrik-ref-ranger-1.jpg`](refs/fredrik-ref-ranger-1.jpg) (214 KB, 768×1152)
- [`refs/fredrik-ref-ranger-2.jpg`](refs/fredrik-ref-ranger-2.jpg) (227 KB, 768×1152)
- [`refs/fredrik-ref-mage.jpg`](refs/fredrik-ref-mage.jpg) (149 KB, 768×1152; JPEG of his PNG, which was over 1 MB)

### The look, from the references

What is actually in the four images, in words, with no game or studio named.

**Render quality.** All four are grounded 3D game-character renders, sharp and even, not cartoon, not clay. They have a "hero asset" cleanliness: no film grain, no lens artifacts, no candid snapshot noise. The faces in the references happen to be near-photographic; that part is **not** the target after 05:19.

**Skin and face (what is in the references, not what we prompt for).** The faces are near-photographic. Skin shows pores, crease lines, a little weathering, and a soft subsurface quality. Hair and beards resolve as individual strands. The ranger faces are lined and lived-in; the mage's face is fair and even; the dwarf's face is heavy-browed and weathered, and is a dwarf's face, not a short human's. We do not ask the model to match this face quality. The prompt asks for grounded heroic fantasy, mature and adult — weathered skin, strong bone structure, eyes of a natural adult size — and Avoid bans photorealism, photographic skin texture, a real person in costume, big eyes, soft rounded features, glowing soft rendering, and an animated-feature look.

**Materials.** The gear is stylised in design — fantasy kit, engraved knotwork, torn hems — and very detailed in surface: cloth weave, leather grain, scuffs, cracked dye, pitted or oxidised metal, dirt in seams, frayed edges, tooled straps. Wear is readable at a glance. The mage's navy cloak has gold geometric embroidery and a slightly tattered hem; her staff ends in a glowing purple crystal, which we do **not** want to copy (Avoid still bans glowing effects and auras).

**Light and backdrop.** A seamless mid-grey studio field, slightly darker toward the top, with a soft contact shadow on the ground. Soft, even key light from slightly above and a little to the front, wrapping the form, with gentle shadows and no hard rim, no candle warmth, and no dramatic night falloff. Colour is muted and naturalistic: earth greens, rust browns, iron greys, navy, cream. No neon, apart from that one crystal.

**Layout.** Each sheet is a full-body turnaround on that grey field (front, sides, back), in a quiet standing rest, arms down, no heroic pose. Heavy, readable silhouettes, especially the dwarf: a massive barrel chest, very short thick legs, huge hands, a big head, a long braided beard with metal rings, layered dark iron plate and a tattered patterned cloak. The rangers wear a tattered green hooded cloak, layered worn leather, a longbow, a quiver and a sword. The mage wears a navy patterned cloak, a leather bodice, pouches, tall boots, and the staff.

**What we take from them, after 05:19 and 05:28:** the gear detail and materials, the heavy silhouettes and folk proportions, the mid-grey studio, and the turnaround layout. **What we leave:** the near-photographic faces and skin, and the soft even light. The generated characters should read as grounded heroic fantasy, mature and adult, not as photo-real people in costume and not as an animated-feature look.

### Recommendation

**Words-only**, on `/v1/images/generations`, is the path for the commissioned 9:16 master. Fredrik, 05:51: no reference-image edits for portraits. After a successful master, a **16:9 turnaround** may still be generated later from that master on `/v1/images/edits` (Test 3). The words-only master is about **$0.08** at 2K medium; with the turnaround, about **$0.17** a character.

[`reference-test.md`](reference-test.md) is **parked**. Tests 1 and 2 (style-reference edits) are not to be run for portraits. The file is kept for the possible later turnaround test only.

## 7. What the system has to guarantee


1. **No price, no call.** Add the image model's per-image price to config. `:llm_prices` is per million tokens and has no image model, so an unpriced call sums as $0 and would never trip a cap. The xAI list prices `grok-imagine-image` and `grok-imagine-image-2.0` (the pricing page now also tiers 2.0 by resolution and quality; read 3 Dec 2026). Commissioning must refuse to run if the model has no price, and must prefer the cost billed in the response when there is one.
2. **No day cap, no call.** `AI_CAP_DAY_USD` is "unset = off", and the hobby-mode doc still describes it as unset on prod, at the older value of 5. Fredrik's decision on 3 Dec 2026 is **10**, and Case will set the Fly secret when the Mac is online. Commissioning must refuse when no day cap is set, check `check_spend_caps` before every call, and record the cost as an `ai_calls` row with its own purpose. That check is also the off-switch, so the feature needs no separate flag.
3. **A per-character limit of one stored master**, plus one stored turnaround generated from it. A failed or moderated attempt that produced no image must not use that limit up. A failed turnaround does not take the master away, and may be retried on its own. A small per-draft ceiling on those failed or held-back calls still applies, so a stuck button can't loop and spend the day cap.
4. **Prompt slots from structured parts only**, built on the server. Name, story and concerns never enter. The look words go through the filter in section 1, and the player cannot see or edit the prompt. `{gender_noun}` comes only from the Pronouns part, as in the slot table.
5. **Storage:** xAI returns temporary URLs by default, so the image must be downloaded when it arrives (or requested as base64) and stored by us. The old port doc points to Tigris. Store the 9:16 master unmodified, and the 16:9 turnaround beside it; CSS (or a derived crop we also keep) does the 3:4 and the seal from the master only.
6. **Kept with the character:** everything in [What video needs](#5-what-video-needs).
7. **Fallback everywhere:** every place that shows a portrait falls back to the initials seal. A missing, deleted or failed portrait must never break a page.

**What the test images should settle** (checks, not tasks):

- Does any text, rune or frame appear? Does the "Avoid:" sentence help, or do the positive lines do it alone?
- Do profiles A and B read apart in the face and posture, not only in the clothes? One test per trait at 1 and at 10 against the same identity, as in Case's A/B pair, checking that the face stays a held, animatable rest.
- Do "chosen one" tells creep in (glow, halo, heroic light) on the warrior and wizard callings?
- Is the figure a waist-up to mid-thigh character portrait, with the bottom edge crossing the thighs above the knees, and with no knees, shins, feet or floor in frame — including profile B, which was cut at the shins in the 05:23 run? Is a dwarf framed from the top of the head to just below the belt, filling the frame with chest, arms and beard, with no legs, boots or floor, and does he still read as grim and hard, not cute? Does the head sit in the top third, and is the face large enough for the 3:4 crop and the seal? Are both hands and any gear inside the frame? Do the crop boxes land on the face, using both the face-relative rule and the percentage fallback?
- `grok-imagine-image` against `grok-imagine-image-2.0`, `1k` against `2k`, and `quality` low against medium, with the cost read from each response, and a check that the 3:4 crop from 2k is sharp enough on the plate.
- Do the six peoples read as adults, and as themselves (dwarf, gnome, halfling in particular), not as humans with a few traits? Does the dwarf read as massive, grim and heavy — a heavily muscled barrel chest, thick arms, a grim, hard, battle-worn face with old healed scars and no fresh wounds, deep lines, a heavy scowl, small hard eyes, a broken and scarred broad nose — not cute, not a doll, not chubby, not a rounded small body, not a bulb or button nose, and not a short human? Does an ex-miner warrior wear work leathers and a warhammer, not plate?
- Do faces read as grounded heroic fantasy, mature and adult — defined anatomy, weathered skin, strong bone structure, eyes of a natural adult size — not as photo-real people in costume, not as an animated-feature look (no big eyes, no soft rounded features, no glowing soft rendering), and without turning non-human folk into humans with traits?
- Do engraved patterns appear without readable text, letters or numbers?
- Is the master on a seamless mid-grey studio field, with a hard directional key, defined cast shadows and real contrast, not soft even light, not candlelight, not a glowing wrap, and not a visible floor?
- Does a 9:16 master hold up as a first frame (clean background, no edge cuts, a neutral rest)?
- Does the 16:9 turnaround show the same person and gear, three full-body views (front, right side, back), on the same grey, with no labels and no mid-thigh crop? If the person is a dwarf, do very short thick legs show on that sheet only, under the same massive chest and grim face?
- Is the face clean — no dirt, grime, soot, blood, smears, sweat or war paint on the face, hands or skin, and no fresh wounds, cuts or bruises — while scars, lines and weathering still show as character? Is the hair unstyled, windblown and uneven, but not filthy or matted with dirt? Do clothes and gear look worn by use, with the state of repair following C: ordinary wear and some mending in the middle, well mended and looked after at high C, frayed and neglected at low C? Is any dust only on clothes and gear?
