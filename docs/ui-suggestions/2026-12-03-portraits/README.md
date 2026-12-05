# Portraits: a video-ready master, cropped onto the page

2026-12-03, updated 2026-12-04. Docs only. Slick's design for generated character portraits, after Fredrik: "Now let us start working on the visuals as per our plan. Let's use Grok Imagine to create photo quality images of the character," and later, "Remember to create the images needed to create videos." The first test of six portraits (4 Dec) led him to drop the photo-real wording: "Photo-real made the dwarf look like a human with dwarfish traits, not a fantasy dwarf." After a stylised 3D film rerun, he pointed at a dwarf turnaround and said, 05:01: "this is the way a dwarf looks, take that to Slick so we can get good prompts out of grok imagine." At 05:12 he said the dwarf reference, and three more, are his own (made with Grok Imagine; the original prompt is lost), and they are the style target. The look is now grounded heroic fantasy character art: mature and adult, a realistic anatomical base with painterly detail, hard directional light, and lived-in, rough wear, generated on a mid-grey studio from words only. His four references remain in [`refs/`](refs/) as a look record; they are not used as edit input for portraits.

**Update 2026-12-05:** the Pronouns part below is now a Sex part, male or female ([decision](../../decisions.md)), set only by the player. `{gender_noun}` follows it: male is `man`, female is `woman`, and an old character with no sex is `person`. The chips he/him, she/her and they/them and the own-words path are gone.

This replaces the "ink wash or woodcut" line in [section 5 of the earlier creation doc](../2026-12-03-character-creation/README.md). It fits the page from [creation v2](../2026-12-03-character-creation-v2/README.md) (direction A, chosen) and the Direction C skin (on for everyone since `UI_MANUSCRIPT` was retired). No image was generated for this doc: the mockup has a labelled placeholder, and test images are run separately with Tales Forge's key.

All character text, scores and prompts below are **examples**, written for this doc. None of it is player data or a measurement.

## Minimal prompt template (approved by Fredrik, 09:37 run)

Fredrik, 09:26–09:37 Europe/Stockholm. After the 08:37 long-prompt cut still underperformed, he made a Grok Imagine image from the simple prompt "elven ranger in a fantasy rpg" and said, 09:26: "i am sure you can do better or it is the prompting - this one is from grok imagine with the simple prompt 'elven ranger in a fantasy rpg'". Nine short raw prompts were written in that style and run with `--raw` (run 093704). He said: "fantastic this is what I am after." This template is now the one to use. The long template in [section 1](#1-the-prompt-template-superseded) is superseded and kept for history.

A `--raw` run sends the prompt file exactly as written: no fixed block, no Avoid list.

### Pattern

```text
<Race> <class> in a fantasy rpg, a man/woman[, dwarf women: with a full braided beard], <build cue>, <at most 2 personality words>, <class gear + one repair cue>, plain neutral background, portrait from the knees up.
```

22–31 words. No Avoid list, or at most five words. Prompts name no artist, franchise or product. All character text, scores and prompts below are **examples**, written for this doc. None of it is player data or a measurement.

### Word budget

- **Opener:** `<Race> <class> in a fantasy rpg`
- **Sex:** `a man` or `a woman`. Dwarf women add `with a full braided beard`.
- **Build:** one short cue (below). Humans may omit it, or add a brief cue such as "ordinary build".
- **Personality:** at most two words, from that character's OCEAN and the race personality in [`docs/worlds/tin-valley/rules/races.md`](../../../worlds/tin-valley/rules/races.md).
- **Gear:** `armour` (warrior), `field kit` (ranger), or `fine clothes` (noble), plus one C repair cue.
- **Close:** `plain neutral background, portrait from the knees up.`

### Race build cues (height rule)

Image models handle body proportions better than heights in metres, so the metres stay here and the prompt uses a short visual cue.

| Race | Height rule (Fredrik, 08:04) | Prompt cue |
| --- | --- | --- |
| Dwarf | seldom above 1.5 m | short and stocky |
| Elf | seldom below 1.75 m | tall and lean |
| Human | ordinary human range | none, or a brief cue such as "ordinary build" |

No other figures in frame. Framing is knees-up for everyone (top of the head to just below the knees, head in the top third). The 3:4 waist-up plate and the 1:1 seal are crops of that master, in code, as decided at 08:04.

### Race personality words

Pulled from Fredrik's race write-up in [`docs/worlds/tin-valley/rules/races.md`](../../../worlds/tin-valley/rules/races.md) on `origin/main`. Used as 1–3 short words. A profile's own OCEAN can differ from the racial typical: extremes on that profile take the cue, and the race words fill any remaining slot. Do not use stern or drab words for nobles unless the race notes call for it (dwarf "grumpy" may; human and elf may not).

| Race | Prompt words | Source in `races.md` |
| --- | --- | --- |
| Human | versatile, resilient, adaptable | Description: "Versatile and resilient, humans adapt quickly, thriving on trial and error." Personality notes: "Neutral baseline, full range of personalities." OCEAN modifiers all 0. |
| Elf | graceful, artistic, patient, aloof, composed | Description: "Graceful, long-lived, and attuned to nature/magic, elves learn from subtle mistakes." Personality notes: "Artistic, patient, aloof and composed." O +2, C +1, E −1, A −1, N −1. |
| Dwarf | sturdy, traditional, reliable, grumpy, steady | Description: "Sturdy craftsmen, dwarves endure failures in harsh conditions, forging strength." Personality notes: "Traditional, reliable, grumpy but steady." O −1, C +2, E −1, A −2, N −1. |

### C repair cues

Conscientiousness is the only repair lever, and it always supplies a cue (middle is not silent). Wear stays on clothes and gear, not on the face.

| C band | Cue |
| --- | --- |
| 1–3, low | frayed worn |
| 4–7, middle | with some mending |
| 8–10, high | well-kept, maintained |

### Dwarf women, beard canon

Dwarf women have full beards. Fredrik, 08:37, in his own words: "And yes Dwarven females have beards (so you cant really tell them apart unless you are a Dwarf)." The minimal line is `a woman with a full braided beard`.

### The 18 minimal prompts (example data)

All eighteen files live in [`test-prompts/`](test-prompts/) as `<race>-<class>-<sex>.min.txt`. Personality scores and the prompt lines below are made-up example data, written so the set has a spread, including the human-warrior C pair (male C 9, female C 2, other scores matching). They are not player data.

| File | Words | C repair | Prompt |
| --- | ---: | --- | --- |
| [`dwarf-warrior-male.min.txt`](test-prompts/dwarf-warrior-male.min.txt) | 25 | high (C 8) | Dwarf warrior in a fantasy rpg, a man, short and stocky, reserved and steady, well-kept, maintained armour, plain neutral background, portrait from the knees up. |
| [`dwarf-warrior-female.min.txt`](test-prompts/dwarf-warrior-female.min.txt) | 31 | middle (C 5) | Dwarf warrior in a fantasy rpg, a woman with a full braided beard, short and stocky, warm and open, armour with some mending, plain neutral background, portrait from the knees up. |
| [`dwarf-ranger-male.min.txt`](test-prompts/dwarf-ranger-male.min.txt) | 27 | middle (C 4) | Dwarf ranger in a fantasy rpg, a man, short and stocky, watchful and curious, field kit with some mending, plain neutral background, portrait from the knees up. |
| [`dwarf-ranger-female.min.txt`](test-prompts/dwarf-ranger-female.min.txt) | 31 | middle (C 7) | Dwarf ranger in a fantasy rpg, a woman with a full braided beard, short and stocky, reserved, steady, field kit with some mending, plain neutral background, portrait from the knees up. |
| [`dwarf-noble-male.min.txt`](test-prompts/dwarf-noble-male.min.txt) | 26 | high (C 9) | Dwarf noble in a fantasy rpg, a man, short and stocky, grumpy and reliable, well-kept, maintained fine clothes, plain neutral background, portrait from the knees up. |
| [`dwarf-noble-female.min.txt`](test-prompts/dwarf-noble-female.min.txt) | 31 | low (C 3) | Dwarf noble in a fantasy rpg, a woman with a full braided beard, short and stocky, watchful and steady, frayed worn fine clothes, plain neutral background, portrait from the knees up. |
| [`elf-warrior-male.min.txt`](test-prompts/elf-warrior-male.min.txt) | 25 | low (C 2) | Elf warrior in a fantasy rpg, a man, tall and lean, calm and still, frayed worn armour, plain neutral background, portrait from the knees up. |
| [`elf-warrior-female.min.txt`](test-prompts/elf-warrior-female.min.txt) | 26 | middle (C 6) | Elf warrior in a fantasy rpg, a woman, tall and lean, reserved and focused, armour with some mending, plain neutral background, portrait from the knees up. |
| [`elf-ranger-male.min.txt`](test-prompts/elf-ranger-male.min.txt) | 27 | middle (C 5) | Elf ranger in a fantasy rpg, a man, tall and lean, quiet and warm, field kit with some mending, plain neutral background, portrait from the knees up. |
| [`elf-ranger-female.min.txt`](test-prompts/elf-ranger-female.min.txt) | 25 | high (C 8) | Elf ranger in a fantasy rpg, a woman, tall and lean, open and composed, well-kept field kit, plain neutral background, portrait from the knees up. |
| [`elf-noble-male.min.txt`](test-prompts/elf-noble-male.min.txt) | 27 | middle (C 4) | Elf noble in a fantasy rpg, a man, tall and lean, warm and watchful, fine clothes with some mending, plain neutral background, portrait from the knees up. |
| [`elf-noble-female.min.txt`](test-prompts/elf-noble-female.min.txt) | 27 | middle (C 7) | Elf noble in a fantasy rpg, a woman, tall and graceful, composed and dignified, fine clothes with some mending, plain neutral background, portrait from the knees up. |
| [`human-warrior-male.min.txt`](test-prompts/human-warrior-male.min.txt) | 22 | high (C 9) | Human warrior in a fantasy rpg, a man, calm and steady, well-kept, maintained armour, plain neutral background, portrait from the knees up. |
| [`human-warrior-female.min.txt`](test-prompts/human-warrior-female.min.txt) | 25 | low (C 2) | Human warrior in a fantasy rpg, a woman of ordinary build, calm and steady, frayed worn armour, plain neutral background, portrait from the knees up. |
| [`human-ranger-male.min.txt`](test-prompts/human-ranger-male.min.txt) | 23 | low (C 3) | Human ranger in a fantasy rpg, a man, curious and watchful, frayed worn field kit, plain neutral background, portrait from the knees up. |
| [`human-ranger-female.min.txt`](test-prompts/human-ranger-female.min.txt) | 23 | high (C 8) | Human ranger in a fantasy rpg, a woman, quiet and warm, well-kept, maintained field kit, plain neutral background, portrait from the knees up. |
| [`human-noble-male.min.txt`](test-prompts/human-noble-male.min.txt) | 24 | middle (C 6) | Human noble in a fantasy rpg, a man, open and calm, fine clothes with some mending, plain neutral background, portrait from the knees up. |
| [`human-noble-female.min.txt`](test-prompts/human-noble-female.min.txt) | 24 | middle (C 4) | Human noble in a fantasy rpg, a woman, watchful and alert, fine clothes with some mending, plain neutral background, portrait from the knees up. |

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

After the clean-faces run (relayed by Case). The Conscientiousness lever worked, but profiles A and B still showed dirt or blood smears on the face. A separate idea — looser prompt framing, with the tight crop left to code — was on hold here; it is taken up at 08:04.

1. **The full clean-face clause sits immediately after the Race look / people line**, so it is read early: "Face and hands washed clean: no dirt, grime, soot, blood, smears, sweat or war paint on the face, hands or skin. Scars, lines and weathering are character and are wanted." The fixed block keeps only a short echo: "Face and hands remain washed clean, with no blood, smears or war paint."
2. **Battle-worn wording reads as old scars, not fresh wounds.** Player words are kept. Where battle words appear (a battle-worn face, ferocious in battle, a scarred nose), the prompt adds "old healed scars, no fresh wounds."
3. **Avoid** adds blood, smears or war paint on the face, fresh wounds, cuts, and bruises.

## Decisions (Fredrik 08:04 race height and build; Case 08:04 knees-up master framing, crops in code)

Fredrik, 08:04 Europe/Stockholm, in his own words: "we need to get the length and build of the different races into the prompt as well, Dwarfs seldom above 1.5 meters, elves seldom below 1.75 humans as is." Case, same minutes, confirmed knees-up framing for everyone, with the tight crops done in code, because the height request needs more body in the frame and the dwarf belt crop had failed twice. At 08:05 Fredrik also asked for warriors, rangers and nobles for all three races and both sexes, as a test set of 18 (example data, in [`test-prompts/`](test-prompts/)).

1. **Height and build go in every race look**, as a measured height plus a visual anchor (head-to-body proportion, limb length, shoulder width next to the head). Image models handle absolute heights badly, so the number never stands alone, and no other figures are put in frame to compare against. Dwarf: short and stocky, seldom above 1.5 m, about four and a half heads tall, broad shoulders about three head-widths across, the head large against a compact heavy frame. Elf: tall and lean, seldom below 1.75 m, about eight heads tall, long-limbed and narrow-waisted, the head small against a long frame. Human: ordinary human height and build, about seven heads tall. A race-to-body table holds these, and is what later races fill in. Heights in metres are not invented for gnome or halfling; their existing relative cues stay until they are measured.
2. **The 9:16 master is knees-up for everyone.** "Framed from the top of the head to just below the knees, standing, whole figure centred, head in the top third of the frame, with empty backdrop above the head. Nothing cut at the sides; hands and weapons fully in frame." The override sentence stays. The dwarf's special belt crop and "No legs or boots" come out. Avoid drops knees and shins, keeps feet, boots, floor and ground, and adds other figures, a second character, and a crowd.
3. **Crops are done in code** from that one consistent frame: a 3:4 waist-up portrait, a 1:1 head-and-shoulders seal, and the full knees-up view (the master itself). Starting fractions are in [Crop rules](#crop-rules), to be tuned against real outputs. One consistent frame means the legs no longer drift in and out, the crops land reliably, and height and build can be read.
4. **Women get the same grounded, adult, heroic treatment** as men: practical gear, no sexualised armour or poses. Avoid names those.

## Decisions (Fredrik, 2026-12-04, 08:37)

Fredrik, 08:37 Europe/Stockholm, after the 18-profile run (sheet-18), in his own words: "the elves are horrible. they look like zombies. And yes Dwarven females have beards (so you cant really tell them apart unless you are a Dwarf)." He asked directly to "find some fantasy art for the races and their descriptions and create something better for the elves."

1. **The elf look is rewritten.** Elves are healthy, graceful, and luminous but not glowing, with fine strong features: warm healthy skin with colour in the cheeks and lips, clear bright eyes set well (not sunken), high cheekbones without hollow cheeks, glossy healthy hair, poised upright posture, and an air of calm vitality. Ageless adult, not childlike. The height and proportion line stays (seldom below 1.75 m, about eight heads tall). Avoid names a gaunt or emaciated look, hollow cheeks, grey, ashen, pallid or sallow skin, sunken or dark-ringed eyes, a corpse or undead look, bare feet, and dirty skin. Prompts name no artist, franchise or product. A short research note is below.
2. **Dwarf women have full beards, as canon.** Fredrik stated this himself. The dwarf look for a woman uses "a full, well-kept braided beard, as all dwarf women have." All dwarves have full beards, women as well as men; only another dwarf can readily tell them apart. This is also recorded in [`docs/worlds/tin-valley/rules/races.md`](../../../worlds/tin-valley/rules/races.md).
3. **Prompts are cut hard, and face and framing come first.** The 18-profile run came out mostly full-length, and several faces had blood or mud: the prompt was too long, so lines at the end were dropped. The new order is short sentences: style opener; knees-up framing (not full-length); face and hands washed clean; race look; class gear in 1–2 lines; player words; compressed OCEAN plus the C repair phrase; a short close that repeats "knees-up framing, clean face." Body plus the fixed block is about two-fifths of its previous length (on average 619 words down to 241, 39%).

### Research, for the elf rewrite (4 Dec 2026)

Used to write the look, not pasted into prompts, and no artist, franchise or product is named in a prompt.

- Classic tabletop descriptions treat elves as graceful and beautiful, not frail: slender and angular, with wide almond-shaped eyes, remaining physically youthful, carefully groomed, their clothes well-kept but practical. "Innate beauty and easy gracefulness" is the through-line, not a gaunt or deathly pallor. ([Greyhawk wiki, "Elf"](https://www.greyhawkonline.com/greyhawkwiki/Elf), summarizing that tradition, including *Races of the Wild*.)
- A later published physical description is explicit that a slender elf is not weak: "It is a mistake, however, to consider them weak or feeble, as the thin limbs of an elf can contain surprising power." Eyes are wide and almond-shaped; clothing is well made. That "not feeble" line is what the zombie portraits missed. ([Pathfinder Advanced Race Guide, Elves](https://pathfinder.d20srd.org/advancedRaceGuide/coreRaces/elves.html); also [Archives of Nethys](https://aonprd.com/RacesDisplay.aspx?ItemName=Elf).)
- What actually went wrong on sheet-18: the nobles especially were grey, hollow-cheeked, sunken-eyed and corpse-thin. Our old line "skin with no glow or sheen," plus "fine-boned" and a late clean-face clause, read as dead matte skin. The healthy look therefore asks for warm undertone, colour in the cheeks and lips, eyes set well, and a poised upright stance, and says "luminous but not glowing" instead of banning sheen. Portrait practice also flags a generic gaunt pale face as a common failure when delicacy is over-weighted ([a short portrait-prompt note on elven features](https://arcaneportraits.com/library/race/elf)).
- Dwarf women and beards are canon because Fredrik said so. The older tabletop tradition is mixed (some basic-set text gave dwarf women short beards; later books often did not). We follow Fredrik, not those books.

## Decisions (Fredrik, 2026-12-04, 09:37)

Fredrik, 09:26 and 09:37 Europe/Stockholm, after he showed a healthy elf ranger from the short prompt "elven ranger in a fantasy rpg", relayed by Case.

1. **Minimal prompts, sent raw, are the template.** Nine short prompts (22–31 words, no Avoid list) were run with `--raw` (run 093704). He said: "fantastic this is what I am after." The long template is superseded and kept. The approved pattern, the race personality words from [`docs/worlds/tin-valley/rules/races.md`](../../../worlds/tin-valley/rules/races.md), the C repair cues, and all 18 minimal prompts are in [Minimal prompt template (approved by Fredrik, 09:37 run)](#minimal-prompt-template-approved-by-fredrik-0937-run) above.

## In short

1. **The approved prompt is the minimal template** (Fredrik, 09:37 run): `<Race> <class> in a fantasy rpg`, then sex, a short build cue, at most two personality words, class gear plus one C repair cue, and `plain neutral background, portrait from the knees up.` 22–31 words, sent raw (no fixed block, no Avoid list). Race personality words come from [`docs/worlds/tin-valley/rules/races.md`](../../../worlds/tin-valley/rules/races.md). The long template in [section 1](#1-the-prompt-template-superseded) is superseded and kept.
2. **Look:** grounded heroic fantasy character art, mature and adult, a clean face, clothes and gear worn by use, **9:16**, a knees-up character portrait (top of the head to just below the knees, head in the top third), with empty backdrop above the head, on a mid-grey studio with a hard directional key and real contrast. Race height and build are in the people line, with a proportion anchor. The sealed-page plate is a **3:4** waist-up crop; the seal is a **1:1** head-and-shoulders crop; both come from the same knees-up master, in code. A light parchment grade, vignette, ink rule and mat are done in CSS, retuned so they do not relight the still.
3. **Where:** the sealed page, the top of the character sheet, and the Look part during the talk. Nowhere else for now. The turnaround is stored only, not shown in this slice.
4. **When:** on request, not on Begin. One master per character, then one stored turnaround generated from that master. The initials seal is the fallback at every step.
5. **Cost guard:** the xAI price list shows per-image prices for `grok-imagine-image` and `grok-imagine-image-2.0`, now also tiered by resolution on the pricing page (docs.x.ai, read 3 Dec 2026). The repo prices no image model, so commissioning must refuse to run without a price and without a day cap. The decided day cap is **$10**. A words-only 2K medium master is about **$0.08**; the turnaround edit is about **$0.09**; both together about **$0.17** a character.
6. **Video is later.** This slice stores the master, a 16:9 turnaround, and what video will need. It does not generate a clip.

## 1. The prompt template (superseded)

**Superseded** by the [minimal prompt template](#minimal-prompt-template-approved-by-fredrik-0937-run) approved by Fredrik at 09:37. Kept so the earlier 08:37 cut and the 18 long example profiles remain readable.


### How it is built

- **Slots come from structured parts only.** The character's name, story, concerns and every other free text never go in. The one exception is the look words, which pass the filter below.
- **Race look and gear stay separate.** `{people_cue}` is body, head, face, hair and beard only, from the people table. Clothes, armour and weapons come only from calling, past, inventory and the player's words, never from race. If the player's words went outside canon ("ex-smith" next to Miner, "warhammer" as a weapon), the nearest canon id still supplies the defaults and the player's own visual words are added after them, verbatim. Where the two disagree, the player's words win.
- **Player words beat OCEAN cues, which beat defaults.** The prompt says so in one sentence.
- **Always an adult.** The template says "An adult". Look words that name a child or teen (child, kid, boy, girl, teen, baby and the like) are dropped, and the player is told.
- **`{gender_noun}` comes from the Pronouns part**, not from a guess: he/him → `man`, she/her → `woman`, they/them, unset, or the player's own words → `person`.
- **No negative-prompt field.** The xAI image page lists no `negative_prompt` and no seed (read 3 Dec 2026). So the exclusions are an "Avoid:" sentence plus positive twins in the style lines ("grounded heroic fantasy character art", "mature and adult", "sculpted hard planes", "defined musculature", "weathered skin", "matte surfaces", "a neutral rest that can be animated"). The Avoid line is kept; patterned gear is allowed, readable writing is not. Photorealism, photographic skin texture, a real person in costume, big eyes, soft rounded features, glowing soft rendering, subsurface glow, and an animated-feature look stay in Avoid. "Not a short human" stays on the dwarf row. Prompts name no studio, brand or franchise.

### The template (fixed text, `{slots}`, `[optional parts]`)

An optional part is dropped, brackets included, when its slot is empty. Short sentences, in this order, so framing and a clean face are read first and repeated at the close.

```text
Grounded heroic adult fantasy character art of a {gender_noun}.
Knees-up: from the top of the head to just below the knees, standing, centred, head in the top third, empty backdrop above. Not full-length. Hands and weapons fully in frame.
Face and hands washed clean: no dirt, mud, blood or smears on the skin.
Race look: {people_cue}
{calling_cue}
[{past_cue}]
[The player also said: {past_words}.]
[Player's words, example: {look_words}.]
{ocean_sentence}
Knees-up framing, clean face.

Light: hard directional key from high to one side, real shadow, mid-grey studio, not a soft glow.
Surface: grounded heroic adult fantasy art, painterly, not a photograph, not a cartoon. Muted earth colours.
Hair: unstyled, windblown, uneven, not filthy.
Clothes and gear: worn by use; repair follows the character. Dust on clothes and gear only.
Face: face and hands remain washed clean.
Avoid: photorealism; cute, chibi, cartoon, a doll; a dirty or muddy face, blood, smears or paint on the face, fresh wounds; gaunt, emaciated, hollow cheeks, grey, ashen, pallid or sallow skin, sunken or dark-ringed eyes, a corpse or undead look; barefoot, dirty skin; full-length, feet, boots, floor or ground; other figures, a second character, a crowd; sexualised armour or pose; readable text; glowing eyes, a halo, an aura of destiny; an epic pose.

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
| human | "a human of this world, ordinary human height and build, about seven heads tall, with a human's skull and hands, a living lined face, no otherworldly traits — adult human proportions, not stylised toward another folk" |
| dwarf | "A dwarf of this world: short and stocky, seldom above 1.5 m, about four and a half heads tall, broad shoulders about three head-widths across, a deep barrel chest, thick heavy-boned arms and short thick legs, the head large against a compact heavy frame. A grim, hard, battle-worn face, old healed scars, no fresh wounds, deep lines, small hard eyes, a broad scarred nose. Not a short human, not cute, not a doll." All dwarves have a full, well-kept braided beard, women as well as men. A woman's prompt uses "a full, well-kept braided beard, as all dwarf women have." Everyone uses the shared knees-up framing. |
| elf | "An elf of this world: tall and lean, seldom below 1.75 m, about eight heads tall, long-limbed and narrow-waisted, with a long neck and long forearms, the head small against a long frame. Healthy and graceful, luminous but not glowing. Warm healthy skin with colour in the cheeks and lips. Fine but strong features, high cheekbones without hollow cheeks, clear bright eyes set well, not sunken. Glossy healthy hair tucked behind slightly pointed ears. Poised upright posture, an air of calm vitality. Ageless adult, not childlike." |
| gnome | "a gnome of this world: a small adult, reaching only to a human's midriff, a large head for the body, bright wide-set eyes, a generous nose and ears, clever quick-looking hands — an adult with a distinct folk silhouette, not a human child and not chibi" |
| half_elf | "a half-elf of this world: a human's height with a slightly lengthened face, larger eyes, and subtly pointed ears, mixing both folk without passing for either" |
| halfling | "a halfling of this world: a small, stocky adult, about half a human's height, a broad round face with laugh lines, a settled cheerful build — an adult, not a human child and not cute-proportioned" |


**Race to body** (height, build, and a visual proportion anchor). Image models handle absolute heights badly, so the metre figure is always paired with the anchor, and no other person is put in the frame to compare against. Later races fill this table in; metre heights are not invented here for folk that have not been measured.

| Race | Height | Build | Proportion anchor |
| --- | --- | --- | --- |
| dwarf | seldom above 1.5 m | short, stocky, heavy-boned, broad | about four and a half heads tall; shoulders about three head-widths across; the head looks large against a compact, heavy frame |
| elf | seldom below 1.75 m | tall, lean, long-limbed, narrow-waisted | about eight heads tall; a long neck and long forearms; the head looks small against a long frame |
| human | ordinary human range | ordinary human build | about seven heads tall |
| half-elf | ordinary human range (already in the people cue) | a slightly lengthened face, mixing both folk | use the human seven-head anchor until a separate measure is written |
| gnome | not yet measured in metres | a small adult, not a child | reaches a human's midriff; a large head for the body (from the existing people cue) |
| halfling | not yet measured in metres | a small, stocky adult, not a child | about half a human's height (from the existing people cue) |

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
Grounded heroic adult fantasy character art of a man.
Knees-up: from the top of the head to just below the knees, standing, centred, head in the top third, empty backdrop above. Not full-length. Hands and weapons fully in frame.
Face and hands washed clean: no dirt, mud, blood or smears on the skin.
Race look: A dwarf of this world: short and stocky, seldom above 1.5 m, about four and a half heads tall, broad shoulders about three head-widths across, a deep barrel chest, thick heavy-boned arms and short thick legs, the head large against a compact heavy frame. A grim, hard, battle-worn face, old healed scars, no fresh wounds, deep lines, small hard eyes, a broad scarred nose. Not a short human, not cute, not a doll. A full, well-kept braided beard with metal rings, which all dwarves have, women as well as men.
Worn work leathers, a padded jerkin, a miner's belt, a warhammer fully in frame. Dust on the clothes and gear only.
Player's words, example: a soot-grey beard, burn scars up both forearms, old healed scars, no fresh wounds, the warhammer worn across his back.
closed stance, head turned a little away, a held reserve; set jaw, pressed mouth, a held sternness; ordinary wear and some mending.
Knees-up framing, clean face.
```

If the player had kept the first-line state (Past "ex-smith", nearest canon Laborer), only two lines change: the past line becomes the laborer phrase ("Work-roughened skin, a sun-darkened neck, coarse linen."), and a new line follows it: "The player also said: ex-smith."

The look words mention burn scars on the forearms. In a three-quarter frame those can show, as long as both arms stay inside the edge. The warhammer must too.

**Example 2: Elara (quick start).** From `priv/adventures/tin_valley/characters/elara_voss.json`: race human, OCEAN O 7, C 5, E 6, A 6, N 4, inventory `travel_cloak` and `hunting_knife`. The file has no calling, past, appearance, pronouns or age. This example sets Pronouns to she/her (the concern text uses "herself"), so `{gender_noun}` is `woman`. Every OCEAN score is in the middle band, so no OCEAN cue is added. She gets a quiet, plain master by design.

```text
Grounded heroic adult fantasy character art of a woman.
Knees-up: from the top of the head to just below the knees, standing, centred, head in the top third, empty backdrop above. Not full-length. Hands and weapons fully in frame.
Face and hands washed clean: no dirt, mud, blood or smears on the skin.
Race look: A human of this world, ordinary human height and build, about seven heads tall, a living lined face, adult human proportions, not stylised toward another folk.
Plain traveller's clothes, nothing that marks a trade of arms or magic. A travelling cloak pinned at the throat; a hunting knife sheathed at the belt, fully in the frame.
a calm neutral rest, ready to be animated; ordinary wear and some mending.
Knees-up framing, clean face.
```

The age phrase is only a style default: the repo says nothing about her age.

**Example 3: elf-noble-female, from the 18-profile test set (example data).** C 7 (middle repair), A 2 (stern), O 2 (plain clothes). This is the short prompt as it now reads, after the 08:37 rewrite.

```text
Grounded heroic adult fantasy character art of a woman.
Knees-up: from the top of the head to just below the knees, standing, centred, head in the top third, empty backdrop above. Not full-length. Hands and weapons fully in frame.
Face and hands washed clean: no dirt, mud, blood or smears on the skin.
Race look: An elf of this world: tall and lean, seldom below 1.75 m, about eight heads tall, long-limbed and narrow-waisted, with a long neck and long forearms, the head small against a long frame. Healthy and graceful, luminous but not glowing. Warm healthy skin with colour in the cheeks and lips. Fine but strong features, high cheekbones without hollow cheeks, clear bright eyes set well, not sunken. Glossy healthy hair tucked behind slightly pointed ears. Poised upright posture, an air of calm vitality. Ageless adult, not childlike.
Fine but worn woven cloth, a light embroidered coat, not new court dress.
Player's words, example: carries a small travel-harp case she has not opened in years.
set jaw, pressed mouth, a held sternness; ordinary wear and some mending; plain drab practical clothes, nothing decorative.
Knees-up framing, clean face.
```

### Test set of 18 (example data, 08:05)

Fredrik, 08:05 Europe/Stockholm, in his own words: "Generate warriors and rangers and noblemen for all three races and both sexes." The files are example data only, written for this test, not player data and not canon characters. They live in [`test-prompts/`](test-prompts/) and also in `/workspace/bobby/portrait-test/prompts/` for the rerun. Each is a full body file in the same shape as the dwarf example: knees-up framing, the race height and build line, the clean-face clause right after the race look, class gear (warrior in armour and arms, ranger in field kit, noble in fine but worn clothes), and a short made-up player line. Dwarf kit is heavy and forged; elf kit is fine and woven; human kit is everyday. Women get the same grounded, adult, heroic treatment, with practical gear. `dwarf.txt`, `profile-a.txt` and `profile-b.txt` are the earlier three-up test and are not overwritten by this set.

OCEAN scores are spread so every trait has highs (8–10) and lows (1–3). The deliberate C-lever pair is **`human-warrior-male` (C 9, high) versus `human-warrior-female` (C 2, low)**: same race, same class, same kit type, and the same O 5, E 6, A 5, N 5. Only Conscientiousness and sex differ. The male line uses "well mended, neat even patches, cared-for oiled leather, sharpened, maintained gear, worn but looked after." The female line uses "frayed, torn, unrepaired clothes and gear, missing buckles, neglected gear."

| file | race | class | sex | O | C | E | A | N | C level |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `dwarf-warrior-male.txt` | dwarf | warrior | male | 3 | 8 | 3 | 3 | 4 | high |
| `dwarf-warrior-female.txt` | dwarf | warrior | female | 6 | 5 | 8 | 8 | 2 | middle |
| `dwarf-ranger-male.txt` | dwarf | ranger | male | 8 | 4 | 5 | 6 | 8 | middle |
| `dwarf-ranger-female.txt` | dwarf | ranger | female | 2 | 7 | 2 | 4 | 3 | middle |
| `dwarf-noble-male.txt` | dwarf | noble | male | 7 | 9 | 6 | 2 | 5 | high |
| `dwarf-noble-female.txt` | dwarf | noble | female | 4 | 3 | 4 | 7 | 9 | low |
| `elf-warrior-male.txt` | elf | warrior | male | 5 | 2 | 7 | 4 | 3 | low |
| `elf-warrior-female.txt` | elf | warrior | female | 9 | 6 | 3 | 3 | 6 | middle |
| `elf-ranger-male.txt` | elf | ranger | male | 8 | 5 | 2 | 8 | 2 | middle |
| `elf-ranger-female.txt` | elf | ranger | female | 3 | 8 | 9 | 5 | 4 | high |
| `elf-noble-male.txt` | elf | noble | male | 6 | 4 | 8 | 9 | 8 | middle |
| `elf-noble-female.txt` | elf | noble | female | 2 | 7 | 4 | 2 | 7 | middle |
| `human-warrior-male.txt` | human | warrior | male | 5 | 9 | 6 | 5 | 5 | high |
| `human-warrior-female.txt` | human | warrior | female | 5 | 2 | 6 | 5 | 5 | low |
| `human-ranger-male.txt` | human | ranger | male | 9 | 3 | 4 | 6 | 9 | low |
| `human-ranger-female.txt` | human | ranger | female | 4 | 8 | 2 | 9 | 3 | high |
| `human-noble-male.txt` | human | noble | male | 3 | 6 | 9 | 3 | 2 | middle |
| `human-noble-female.txt` | human | noble | female | 8 | 4 | 5 | 4 | 8 | middle |

The player lines in those files are made-up example data, written so each portrait has a distinct visual hook. They are not from a real player.

## 2. The look

![Mockup at 1280 px (example, placeholder master and crops)](mockup-1280.jpg)

![Mockup at 390 px (example, placeholder master and crops)](mockup-390.jpg)

[`mockup.html`](mockup.html) is the source. The picture is a labelled placeholder. The dashed lines are a framing guide, not an image.

- **Master aspect: 9:16.** Image-to-video always matches the still's aspect ratio; `aspect_ratio` on the video call is ignored (xAI video overview, read 3 Dec 2026). The still's ratio is the video's ratio, so the master has to be one the character can move in. **9:16**, not 16:9: a standing knees-up figure needs height, empty backdrop above the head, and a large enough face to crop. 16:9 would shrink the figure into a wide empty room, and the 3:4 waist-up crop would be short of pixels. 3:4 is also on the video list, but it leaves less room to animate. 9:16 also fills a phone; a later clip can use the same 3:4 crop box as the still when it sits on the parchment plate.
- **Request 2k.** The image API offers `1k` (default) and `2k`. A 9:16 2k master (about 1152×2048 if 2k is the long side) leaves a 3:4 face crop of roughly 700–1000 px on the long side, which is enough for the 230 px plate and a sharp seal. A 1k master would make that crop tight. The pricing page now tiers `grok-imagine-image-2.0` by resolution and quality (read 3 Dec 2026); 2k may cost more than 1k. The recorded cost is whatever the response bills, and the call still refuses without a price in config.
- **One image, three views, master left untouched.** Generate 9:16 once, knees-up. Store that file unmodified. The 3:4 waist-up plate and the 1:1 seal are CSS (or pixel) crops of it, never a second generation and never a write back over the master. The full knees-up frame is the third view (the master itself), and may be offered later as a "full picture".
- **Framing of the master:** knees-up for everyone. Framed from the top of the head to just below the knees, standing, whole figure centred, head in the top third of the frame, with empty backdrop above the head. Nothing cut at the sides; hands and weapons fully in frame. This crop overrides any stance or posture wording below. Feet, boots and the floor stay out. Why this, after the belt crop failed twice: one consistent frame means the legs no longer drift in and out, height and build can be read (a dwarf's large head and short legs, an elf's small head and long limbs), and the 3:4 and 1:1 crops land on a predictable place in the file. The earlier mid-thigh and dwarf-belt crops are withdrawn.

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

The 9:16 master is knees-up, with the head in the top third and empty backdrop above it. All play-surface pictures are crops of that one file, done in code, never a second generation. Coordinates below are fractions of the master, with `(0, 0)` at the top left and `(1, 1)` at the bottom right. They are **starting values**, to be tuned against real knees-up outputs: a dwarf's head occupies more of the frame than an elf's, so a box that clips an elf may still cut a dwarf's beard, and the other way around.

Why fractions of a consistent frame, rather than hoping the prompt crops tightly: one knees-up composition means the legs no longer drift in and out, the plate and the seal land on a predictable place, and height and build stay readable in the master.

A face-relative box is still preferred later, if we can find the face, because it will track a slightly high or low head. Until that is proven on real output, code should use the master-fraction boxes. Clamp every box inside the master; never cut the top of the head.

Let the master width be `W` and its height be `H` (`W/H = 9/16`).

**Full knees-up view** (the master itself, and a possible later "full picture"):

- The entire frame: `x 0.00–1.00`, `y 0.00–1.00`. No crop.

**3:4 waist-up portrait** (the sealed-page plate):

- Starting box, exact 3:4, full useful width: width `0.85 W`, centred, so `x 0.075–0.925`. Height must then be `(0.85 W) × 4/3 = 0.6375 H`, from the top, so `y 0.00–0.6375`.
- On a seven-head human in a knees-up frame, that bottom edge sits about the waist to the hips. An elf (longer legs, smaller head) will show a little more torso; a dwarf (larger head, shorter legs) will show a little more of the thigh. Tune the bottom edge first if a race's waist falls badly.
- Later, from the face if we can find it: top is 0.25 face-heights above the hairline; bottom is about 2.2 face-heights below the chin (around the waist); left and right pad equally to make 3:4, never tighter than 0.3 face-heights from the ears.

**1:1 head-and-shoulders seal** (the circle at the top of the sheet):

- Starting box, exact 1:1, sized to keep a dwarf's larger head and an elf's smaller one: `y 0.00–0.48` (headroom, the whole head, and the upper chest). The side is `0.48 H`, so the width is `0.48 × 16/9 ≈ 0.853 W`, centred: `x 0.0735–0.9265`. The visible seal is the circle inscribed in that square.
- Later, from the face if we can find it: a square centred on the face, shifted a little up so the eyes sit on the upper third of the circle; side length about 1.7 face-heights. Hair and both ears in; no hard crop through the crown.

A tap on the circle seal opens the 3:4 plate in a sheet, so the tighter portrait is always one tap away. The full knees-up master is not the default play surface in this slice, except perhaps later as a "full picture."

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
A turnaround of the same person as the input: identical face, body, hair, clothes and gear.
One wide 16:9 sheet, three full-body views in a row: front, right side, back. Head to boots, not a knees-up crop. Same scale, clear grey between figures. No text, no labels, no fourth view.
Keep the race height and build of the input: a dwarf short and stocky, seldom above 1.5 m, about four and a half heads tall, large head, short thick legs, a full beard on women as well as men; an elf tall and lean, seldom below 1.75 m, about eight heads tall, healthy and graceful, warm skin, not gaunt or undead; a human ordinary height, about seven heads tall.
Face and hands washed clean, matching the input: no dirt, mud, blood or smears added.
Clothes and gear keep the input's state of repair. Hard directional key, mid-grey studio, painterly adult fantasy art, not a photograph.
Avoid: photorealism; cute, chibi, a doll; a dirty or muddy face, blood or smears, a corpse or undead look; other figures, a crowd; sexualised armour or pose; readable text or view labels; changing the face, body, hair, clothes or gear from the input.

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
- Is the figure framed from the top of the head to just below the knees, standing, centred, with the head in the top third and empty backdrop above it — not full-length? Are feet, boots and the floor out of frame? Is the face clean, with no blood, mud or smears? Are hands and weapons fully inside? Does a dwarf still read as grim, hard, short and stocky, about four and a half heads tall, with a large head against a compact frame, and not cute? Does an elf read as tall, lean, healthy and graceful — warm skin with colour in the cheeks and lips, clear bright eyes, not gaunt, grey, sunken-eyed or corpse-like — about eight heads tall, with a small head against a long frame? Does a dwarf woman have a full, well-kept braided beard, as all dwarf women have? Does a human read as about seven heads tall? Are there no other figures in the frame? Do the starting crop boxes keep the head well inside the 3:4 plate and the 1:1 seal for all three races, without cutting the crown?
- `grok-imagine-image` against `grok-imagine-image-2.0`, `1k` against `2k`, and `quality` low against medium, with the cost read from each response, and a check that the 3:4 crop from 2k is sharp enough on the plate.
- Do the six peoples read as adults, and as themselves (dwarf, gnome, halfling in particular), not as humans with a few traits? Does the dwarf read as massive, grim and heavy — a heavily muscled barrel chest, thick arms, a grim, hard, battle-worn face with old healed scars and no fresh wounds, deep lines, a heavy scowl, small hard eyes, a broken and scarred broad nose — not cute, not a doll, not chubby, not a rounded small body, not a bulb or button nose, and not a short human? Does an ex-miner warrior wear work leathers and a warhammer, not plate?
- Do faces read as grounded heroic fantasy, mature and adult — defined anatomy, weathered skin, strong bone structure, eyes of a natural adult size — not as photo-real people in costume, not as an animated-feature look (no big eyes, no soft rounded features, no glowing soft rendering), and without turning non-human folk into humans with traits?
- Do engraved patterns appear without readable text, letters or numbers?
- Is the master on a seamless mid-grey studio field, with a hard directional key, defined cast shadows and real contrast, not soft even light, not candlelight, not a glowing wrap, and not a visible floor?
- Does a 9:16 master hold up as a first frame (clean background, no edge cuts, a neutral rest)?
- Does the 16:9 turnaround show the same person and gear, three full-body views (front, right side, back), on the same grey, with no labels and no mid-thigh crop? If the person is a dwarf, do very short thick legs show on that sheet only, under the same massive chest and grim face?
- Is the face clean — no dirt, grime, soot, blood, smears, sweat or war paint on the face, hands or skin, and no fresh wounds, cuts or bruises — while scars, lines and weathering still show as character? Do women read as grounded, adult and practical, with no sexualised armour or poses? In the 18-profile set, does the human-warrior pair show the C lever clearly (male, C 9, well mended and looked after; female, C 2, frayed and neglected), with the same race, class, kit type and the same O, E, A and N? Is the hair unstyled, windblown and uneven, but not filthy or matted with dirt? Do clothes and gear look worn by use, with the state of repair following C: ordinary wear and some mending in the middle, well mended and looked after at high C, frayed and neglected at low C? Is any dust only on clothes and gear?
