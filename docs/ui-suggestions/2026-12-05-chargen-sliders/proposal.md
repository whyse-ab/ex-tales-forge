# Character sheet: compact edit, quiet provenance, numbered sliders

**Status, 2026-12-05.** Built in two PRs: the sliders and points left (#765), then inline edit and the quiet mark (the PR that adds this file). Sex (male or female) replaced Pronouns, so the chips line in change 1 now reads "Sex, people, calling and past". The Look line and the stat reason lines in the mock are examples, not shipped data: no reason lines ship yet. The mock images are not in the repo. Decision: [points left, not give-and-take](../../decisions.md).

A proposal for the live creation page (direction A). Phone first, 44px targets, existing parchment. No PR: Fredrik agrees the content in chat, then Bobby builds.

All character text, scores and reasons below are **example data**, taken from Fredrik's 5 Dec screenshots of Gav where they appear, and invented for the mock where they do not (the Look line and the stat reason lines). None of it is player data or a measurement.

The live code this sits on: `CreationPage`, `CreationSheet`, `CreationSheetStats`, `CharacterCreation` point-buy (`priv/characters/creation.json`: budget 75, range 3–18, one point per base stat point), and `Adjustments` (today: zero-sum swaps only). Colours and type are the manuscript tokens: EB Garamond, Cormorant SC, ink `#2a2016`, accent `#922a1d`, gold `#d4b06a`, rule `#c9b78c`, panel `#f4ead2`, muted `#5a4a31`, tap `2.75rem`.

## Ranked changes

1. **Compact inline edit.** The Change / Save / Cancel row is the first thing that is too loud and too tall on Fredrik's top screenshot. Tap the value itself to edit. A small pencil is the affordance. Save on blur or Enter. A 44px ✕ cancels (Escape too). No button row. Chips for pronouns, people, calling and past stay as they are.
2. **Drop the “your words” marker.** Player-written values need no stamp. Only a GM-filled value keeps a quiet “GM's suggestion” mark: a small muted italic, a faint quill, and an accessible name. The opening quote under the name (“In your words: …”) stays; that is the player's first line, not a provenance tag on every part.
3. **Numbered OCEAN sliders you can actually hold.** Keep the pole words he already likes. Give the thumb a 44px grip with the number in it, 44px −/+ steppers, `role="slider"`, and a one-time hint (“Drag the marker, or tap − and +.”). The present diamond is 0.7rem and the track is `role="img"`; neither reads as something you can change, and the number is hidden.
4. **The same slider for the six attributes, with a points-left counter.** Pole words at each end so the number means something. Recommend **(a) a visible “points left” counter**, not (b) give-and-take: players know (a) from tabletop, and give-and-take feels like the sheet moving other stats behind your back. Today's hint (“Tap a stat to take a point from it, then the stat to give it to”) is (b), and it is how the code works now. The underlying rule already has `points_left/1` and already allows unspent points; the sliders should follow that.

Mocks: `mock-390.png` (phone), `mock-1280.png` (wide), `before-after.png` (prod screenshot vs this). Source: `mock.html`.

## Pole words (attributes)

The same register as the OCEAN poles already on the page (set in their ways / curious, careless / careful): short, character-shaped, not a diagnosis and not an insult at the low end.

| Stat | Low | High | Why |
| --- | --- | --- | --- |
| STR | slight | mighty | “Feeble” judges the character. “Slight” is a build word a 3 can wear. “Mighty” is the heroic high. |
| DEX | clumsy | nimble | Clear, a little comic, not cruel. The pair already sounds like this page. |
| CON | delicate | hardy | “Sickly” sounds like a diagnosis. “Delicate” is a body word; “hardy” is the right high word (better than “tough”). |
| INT | simple | brilliant | “Dull” insults the player. “Simple” fits this world's register. “Brilliant” is clearer than “clever”. |
| WIS | rash | wise | A character flaw, not an insult. “Wise” is the plain name of the stat. “Heedless / perceptive” is a shade more precise, but longer, and it starts to overlap Careful. |
| CHA | awkward | charming | Social, not looks. “Awkward” is fair; “plain” would be a face. |

OCEAN poles stay as they are in `CreationSheet`: set in their ways / curious, careless / careful, private / outgoing, guarded / trusting, unshaken / easily rattled.

## Point-buy rule (recommend a: points left)

Confirmed against `origin/main` (`CharacterCreation`, `Derive.Stats`, `Adjustments`, `priv/characters/creation.json`).

- The budget is **75 points**, spent on **base** stats (before race modifiers). Cost is **linear: one point per base stat point**. There is no rising cost curve (that curve is only for skills).
- `points_left = 75 − sum(base stats)`. Spending less than 75 is already allowed: “the budget is a maximum; points left unspent stay unspent.”
- Each **base** stat and each **final** stat (base + race modifier) must stay in **3–18**. A move that would break either is blocked. (Today, a blocked tweak is parked with a reason; keep that.)
- The slider shows the **final** number, the one that will be on the character. Raising spends one remaining point and adds 1 to that stat's base (and so to the final). Lowering subtracts 1 from the base and frees one point.
- **Raise is blocked** when `points_left` is 0, when the base would exceed 18, or when the final would exceed 18. **Lower is blocked** when the base or the final would go below 3. A race bonus of +1 therefore makes the visible floor 4 and the visible ceiling 18 at base 17; a race penalty of −1 makes the visible floor 3 at base 4.
- The “points left” counter is on the 75-point **base** budget, not on the sum of the displayed (post-race) numbers. In the Gav example the six displayed scores sum to 77; if he is Human with +1 to two stats, the base total is 75 and points left is 0. All + buttons are disabled until a stat is lowered.
- This is a behaviour change on the page. Today's `Adjustments` only record zero-sum `{:swap, from, to}` taps, which is why the hint is give-and-take. Bobby will need a raise/lower (or `set_stat`) path that can leave points unspent. The rule itself already allows it.

Reject (b) give-and-take as the main gesture: it is two taps, it hides the budget, and it feels as if the other scores move without you. A player who wants to take from DEX to give to STR still can: they lower DEX (a point appears) and raise STR.

## Slider spec

Shared by OCEAN and the six attributes. `--ms-tap` (44px) for the thumb, the − and + steppers, and the value-edit target.

- **Track.** A 2px muted rule with light ticks, gold thumb. The thumb is a 44×44 rounded square with a slight gold edge, two small grip ridges, and the number in ink, in Garamond, centred. Not the present 0.7rem diamond.
- **Poles.** Italic Garamond at each end, the stronger pole in accent when the value leans (OCEAN already does this at 2.5 from the middle of 1–10, i.e. 1–3 and 8–10). For attributes, lean low at 3–8, high at 13–18, even at 9–12 (around the suggested base of 12).
- **Steppers.** 44px − and +, accent, disabled (opacity 0.45) at a hard end or when a raise would spend a point that is not there.
- **OCEAN range.** 1–10, step 1, no budget (as `Derive.Leaned.range/0`; the stored schema allows 0–10, but the page uses 1–10).
- **Attribute range.** Final 3–18, step 1, one base point each, budget 75, as above.
- **One-time hint** under the first OCEAN scale, until the first nudge: “Drag the marker, or tap − and +.” Then it goes. Do not leave a permanent hint the way the stat line does today.
- **Points left** sits in the “The sheet” heading row, always visible in that block: “Points left: 0”. When it is 0, a short muted line may read “Lower a stat to free a point.”

### Accessibility

Each track is a slider, not an image (today it is `role="img"`).

- `role="slider"`
- `tabindex="0"`
- `aria-label`: the trait or stat name
- `aria-valuemin`, `aria-valuemax`, `aria-valuenow`
- `aria-valuetext`: the number plus the wording already used on the page, e.g. “8, rather curious”, “5, between the two”, “15, rather nimble”, “11, between slight and mighty”
- Arrow keys nudge one step; Home / End jump to the ends, still obeying points left and the 3–18 / 1–10 limits
- −/+ have names: “Toward careless”, “Toward hardy”
- Disabled steppers are `aria-disabled="true"` and say why when a raise is blocked by the budget: “No points left”

## Edit pattern

- The value row is the control, minimum 44px tall. A muted pencil (✎) sits at the end of the value, not a boxed “Change” or “Write my own”.
- Tap or Enter on the value opens an inline field in place, focused, same type as today (text, textarea, or the canon select). There is no Save button. Blur or Enter saves (`save_part`). Escape or the 44px ✕ cancels (`cancel_edit`) and restores the last saved value.
- The struck-through previous value, gold wash on a fresh part, and canon chips are unchanged. Chips still appear only while the part is not player-set.
- Locked while “Begin the tale” is running, as today.

## Markers

- If `set_by` is the player (or a tweak), render nothing. Drop “✒ your words”, the quoted-words variant, and “✒ your change”.
- If `set_by` is the GM, a single quiet line under the value: a faint quill and “GM's suggestion”, in muted italic at about 0.8rem, not in accent. The part's accessible description is “GM's suggestion”.
- The header quote under the name stays.

## Stat reasons, beside a slider

The v2 doc still wants a live reason under each number (“warrior”, “+1 miner”, “surly”). That still fits: one muted italic line under the track, not inside the thumb, and only when there is a reason. On a 390px sheet it must stay to one short clause. It must not fight the pole words.

The live page does not show these reasons today (`CreationSheetStats` is the number in a box, nothing under it). Putting sliders in is the moment to add them back. In the mock the reason lines are invented example data.

Parked tweaks keep their current list and Discard button, under the block.

## What the mock shows

- Name in the inline-edit state, with the ✕, no Save / Cancel row.
- Pronouns, People, Calling and Past as player-written values, no “your words” marker, a quiet pencil each.
- Look as a GM-filled value with the quiet “GM's suggestion” mark (example text).
- The sheet as six sliders, “Points left: 0”, pole words, + disabled, example reason lines.
- OCEAN with the number in the thumb, 44px −/+, pole words as now, and the one-time hint.
