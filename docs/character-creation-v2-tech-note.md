# Character creation: why it looped, and what to rebuild

Bobby, 2026-12-03 (Stockholm). **Diagnosis from code only, no changes.** Fredrik's Mac was offline, so no prod data was read (see "What the logs would confirm"). Code read: `origin/main` at 32d0a44b, which includes #725 and #726. Slick's v2 is docs PR #727 (head 85c8940), direction A.

## Where it stands now (slice 7, 2026-12-04)

Sections 1–8 below are the diagnosis of 2026-12-03, kept as the record of why the page was rebuilt. The slip, `Agreed.merge`, the `accept` move and the turn cap they describe are all gone. Today:

- **Parts are the only state.** `TalesForge.Characters.Creation.Parts` holds each part with who set it (`:player`, `:tweak`, `:gm`), the player's words and the turn. `Parts.put/3` writes the parts map; a draft is written through `Declined.put_all/3`. A GM write never replaces a part the player or a tweak set. Old stored drafts are brought up to date on read (`Parts.Stored`), with no migration.
- **The player sets the people, class and origin.** The line is read first, for free (`Read.Aliases`), then by Jev for what is still missing (`Read.Jev`), or the player taps a canon chip or picks from the list. The GM never sends them: they are not in the reply schema, and `Proposal` drops them. The **sex** (male or female, `Sex`) is the player's too: a self-description in the line (`Sex.Line`) or the Male and Female chips, never the GM or the fill, and it is required to begin (`Parts.ready?`), so the Begin hint points at the chips. Old `pronouns` are mapped to it on read (`Sex.map/1`, no migration). The GM writes prose (`say`, story, look, carry), the name when empty, and the stat and OCEAN leanings.
- **Declined values.** When the player replaces or clears a GM value, it goes on `Draft.declined` (`Declined`, the last five per part). The GM's writes of a declined value are dropped, the table note lists them, and the chips never offer them.
- **Editing in place.** The name, the bearing, the look and the story are edited where they are. The value is the control: a tap on it, or on the pencil at its end, opens the field (`edit_part`). Enter or a blur saves it (`save_part`). Escape or the 44px cross cancels it (`cancel_edit`). A blur with no change is a cancel, so it never turns a GM value into the player's. A blank save clears the part. There is no Save or Cancel row. The `InlineEdit` hook (`assets/js/inline_edit.js`) sends these events and keeps the focus. The people, calling and past are pickers (`CreationPickers`), and the sex is a pair of words. The old value stays struck through until the GM's next line (no timer).
- **Marks.** Only a value the GM set has a mark: a quiet "GM's suggestion". The player's words and the player's tweaks have none. The line under the name is the player's first line as a quote, with no label.
- **Stats and scales.** Each of the six stats and each OCEAN scale is one slider with a 44px thumb and 44px minus and plus buttons. The six stats show "points left" (`CharacterCreation.points_left/1`). A step raises or lowers one stat and the points left change. Nothing moves another stat. Unspent points are allowed. The slider keys follow the slider pattern: arrows step, Home and End jump.
- **Net tweaks.** `Draft.adjustments` is the net per-stat and per-scale offset (`Adjustments.Net`); a tweak that no longer fits is parked with its reason, not lost.
- **Saves are compare-and-set** on the row's `updated_at` (`CharacterDrafts.put/3`), redone on the newer row up to twice; when that still fails the player's words go back where they typed them. Begin claims the row the same way (`CharacterDrafts.claim/2`), inside the session transaction, so a stale page makes no session. There is no unguarded delete.
- **Begin** needs a name, people, class and origin, and only the player ends the talk.
- **The fill on Begin** (`Fill`, `CreationLive.FillOnBegin`). The stats, skills and OCEAN stay Elixir defaults (`Derive`). The first click of Begin, with a text part blank (look, carry or story), asks the GM once for the blanks only (`LLM.complete_creation_fill/3`, purpose `creation_fill`, at most 400 output tokens, 10 s, no retry) and shows the answer once, written as the GM's parts (never over a part the player or a tweak set, never a declined value). The button is busy and disabled meanwhile. The result is saved over the stamp the fill began with: a newer row (the player typed, or another window saved) drops the fill and shows the latest row. A failed, slow or capped call writes nothing: the page keeps the defaults and the blanks, says so, and the next click begins. The next click claims the row. The log line has `status`, `error_type`, `http_status` and the draft id only. Cost: about $0.002 per Begin (the prompt is the talk and the table note, with no canon lists), against `AI_CAP_SESSION_USD` (per draft) and `AI_CAP_DAY_USD`.

## 1. Recommendation, and the root cause

**Recommended shape (C): Elixir owns the character as a map of parts, and a cheap typed read of the player's line fills it before the GM speaks.**

- Each part records who set it.
- The GM LLM then writes prose and gap-fills text parts only.
- The call-types rule already says this: free text in, typed out is a Jev call, and the LLM is for prose.
- Cost is about the same as today (section 5).

**Root cause: progress is gated on the GM saying "accept", and everything the GM understood on any other turn is thrown away.**

1. `Agreed.merge/2` changes only on `move: accept`. An `accept` is valid only if name, people, class and origin are all present (`Proposal.check/2`, `Agreed.complete?/1`).
2. On `ask` and `refuse` replies, `Conversation.accept/3` updates only `Slip.Fold` (name, origin, line, appearance, personality).
   - **people, class and the stat/OCEAN leanings from a non-accept reply are dropped.** The slip has no field for them.
   - `LiveSheet.picks/1` returns nil without `agreed`, so stats and OCEAN show "—" until the first accept.
   - That is what Fredrik saw: "Origin not chosen", all "—".
3. The GM's only memory is the chat plus one table-note line: `The slip so far: name none yet; origin none yet; line none yet.` (`Prompt.state/2`).
   - The system prompt tells it to leave a field null until agreed.
   - So it never writes "miner" into the state, and the note says "origin none yet" next turn.
   - **That is a self-reinforcing loop: the GM re-asks what it was never allowed to store.**
4. The prompt makes the loop likelier:
   - The #721 options rule says any people/class/origin question must first name 2–3 labelled options (`system.txt`, the "ask" bullet).
   - "Ask ONE question at most", "never accept without a name" and "the name question offers names" all compete for the single question. With people, class and origin all unresolved, the options question wins every turn.
   - The name is never asked, so `accept` never becomes legal.
   - A premature `accept` without a name is rejected as `incomplete_accept`, retried once, then becomes the fixed apology.
5. Reproduced from code with a scripted adapter (`/tmp/repro_loop.exs`, a throwaway script, not committed):
   - Replies that are `ask` with people, class and origin set show a slip with only `origin: "Miner"` and `line`, `agreed?: false`, `sheet?: false`.
   - After "yes miner", the state is still not agreed.
   - A reply that is `accept` without a name is rejected with `incomplete_accept`.
   - Nothing in the code can move a player-stated origin into state.

There is no code bug. This is the design: the single-bit "agreement" gate with no per-part state. Prompt tuning would reduce the loop but cannot make it impossible, which is what Slick's four failures require.

### What the logs would confirm later (not read)

`ai_calls` holds no reply text (tokens, cost, status, `meta`, `draft_id` only). The evidence is in two other places:

- Fly logs: `creation_gm rejected reason=… draft=… try=…` warnings.
- The stored draft's conversation term in `character_drafts`.

Hypotheses:

- **H1:** every reply was `move: ask` with origin null. Check the stored draft's turns.
- **H2:** there were no `incomplete_accept` rejections, which means one call per line and no 2-call rows. Check `ai_calls` per `draft_id`.
- **H3:** output tokens were small and the same on all three turns, so there was no accept paragraph. Check `ai_calls.output_tokens`.
- **H4:** the three replies reuse the example's form from `Prompt.example/1`, which is built from the first three labels (Human Cleric Laborer, Dwarf Druid Innkeep, …). The repeated pair is the model adapting that form to "dwarf warrior". Check the reply text in the draft.

## 2. What the current architecture makes hard

- The unit of state is one `Proposal` (the whole core), so there is no part-level state, no provenance and no "declined".
- The GM LLM is both the parser of the player's line and the author of the reply. Parsing happens only inside the prose call, so a part can't show before the 1.5–5 s reply.
- `Slip` (5 text fields), `Agreed` (core + cues + leanings) and `Draft.adjustments` (tweaks) are three unrelated records of "what the character is".
- The prompt carries behaviour that code should enforce: never re-offer, never accept without a name, options format, "never end the talk".
- Names, places and people are not data the system can validate:
  - `canon.json` has only peoples, classes and origins.
  - There are no naming pools.
  - Names come from the model, unvalidated.
- The 24-line cap and the "must accept on the last line" rule are prompt-level and cap-level hacks around the same gate.
- The whole chat is re-sent each turn, so a longer talk costs more per line (the state, not the history, should carry it).

## 3. What a rebuild can reuse

| Reuse as is | Notes |
|---|---|
| `Derive` + `Derive.Stats` + `Derive.Leaned` | Pure: ids and leanings in, legal stats, skills and OCEAN out. Needs a breakdown function for "reasons under each number". |
| `Leanings` (words, clamp, merge) | The clamp and merge rules carry over. The extract step emits the same words. |
| `Adjustments` + `Tweaked` + `Tweaks` | Keep the swap and nudge rules. Fix the three #726 notes (section 6). |
| `CharacterDrafts.Store` / `Term` / `Keep` | Saves after every line and every tweak, and `Term.upgrade` fills new fields, so no migration. |
| `Begin` (and `Story`, `Cues`) | Needs only `picks` plus a "fill blanks" step in front. |
| `Checks`, `Context`, `Sheet`, `Skills`, `Spread` | The rules engine, unchanged. |
| `LLM.complete_creation_gm`, spend caps, `ai_calls` tagging by `draft_id` | Keep, with a smaller schema. |
| `Prompt.system` canon lists, `Proposal` validation helpers (ids, numbers, text) | Keep the validation functions; drop the move gate. |
| `IntentJev` plumbing (named endpoint, timeout, fallback) | Template for the extract call. |
| `FromText` (old description model: one call, labels with confidence) | Already the same idea. Mine its label and confidence handling before slice 4 deletes the old flow. |

Replace or delete:

- `Agreed`
- `Slip` / `Slip.Fold`
- the `move` field and the options rule
- `Conversation.accept/3` and its gate
- the 24-line cap
- `LiveSheet.picks/1`'s nil-until-agreed

## 4. Is one GM call per turn returning structured fields the right model?

**No, not as the only source of state.** Three reasons:

1. Parsing the player's line and writing prose are different jobs. Doing both in one reply ties the page to the GM's mood and to the slowest part of the call.
2. `docs/call-types.md` says free text in, typed out is Jev or Elixir, and the LLM is for prose. The `creation_gm` exception was for a small closed schema, and it has grown to 20 fields with a gate.
3. The extract is cheap and fast. Jev measured 0.23–0.25 s and about $0.00004–$0.0002 per call (`docs/design-jev-intent.md`). An LLM call takes 2–5 s.

**What each source does best:**

- **Elixir alias match:** "dwarven" → dwarf, "ex-miner" → miner, "warrior" → warrior. Exact and free. Keep the player's span as the verbatim words.
- **Jev Choice over canon ids:** it answers with a label, a confidence and every label's probability. Use it for paraphrase ("surly" → guarded and private), for the nearest origin ("ex-smith" → Laborer, with a "none of these" label), and for stat and OCEAN leanings. It never writes text, and numbers are its weak spot (not needed here).
- **GM LLM:** the margin prose, the gap-fill of text parts (name, look, story, with set_by GM), and the one question.

**Risks:**

- Jev needs `TYPESAFE_INTENT_API_KEY` on the prod app. I don't know whether it is set, and the Mac is offline. Fallback: Elixir aliases only, and the GM LLM fills the rest.
- Jev's label sets are fixed at build time, so each adventure's canon is a label set that Elixir assembles.

## 5. Cost per creation

Prices: grok-4.20-0309-non-reasoning at $1.25 in, $0.20 cached, $2.50 out per 1M tokens. Jev is about $0.042 per 1M input tokens, with no cache discount. Baseline is the measured $0.012 typical (about 6 lines) before #725, $0.014 after. These are estimates, ±30%, from the prompt sizes in code (system about 2.1k tokens, schema about 0.5k, state or table note about 0.3k, output 0.1–0.5k).

| Shape | Per line | Typical (6 lines) | 24 lines | Notes |
|---|---|---|---|---|
| **S0 today** (#725, one structured call) | about $0.002 | **$0.014** | $0.13 (worst case $0.51) | History re-sent, so lines get dearer. |
| **S1** one redesigned call (parts with set_by, no gate, state as JSON) | about $0.0022, turn 1 about $0.0065 | **about $0.017** | about $0.10 | The page fills only as the GM answers. |
| **S2** a separate cheap LLM extract call plus the GM call | about $0.0045 | about $0.03 | about $0.19 | No cheaper xAI model is priced in config, so this doubles the cost. |
| **S3 (recommended)**: Elixir aliases, then Jev Choice, then a prose-only GM call with the state in the prompt | about $0.0021 (Jev about $0.0001) | **about $0.014** | about $0.06 | The state replaces the history, so only the last few lines are sent. The cost per line stays flat. |
| Elixir-only extract + prose GM | about $0.002 | about $0.013 | about $0.06 | Free extract, but fails on paraphrase. It is S3's first pass. |

Notes:

- The first turn costs more in S1 and S3 (about $0.006). It writes all parts (name, look, story) in one go, about 400 output tokens ($0.001), plus the uncached system prompt.
- "Begin" with blanks adds at most one fill call (`creation_fill`), about $0.002; at most $0.003 with six long lines.
- With the cap gone, set the per-draft spend cap on prod (`AICalls.Draft`, env vars currently unset). That is Fredrik's option, not done.

## 6. Slick's "What the system has to guarantee" (PR #727), item by item

1. **Parts update on the same turn, before or with the GM's prose.**
   - *Today: no.* Parts exist only on accept, and non-accept fields are dropped.
   - *Needs:* a per-part state in the draft, an Elixir alias read, then a Jev read (about 0.25 s), run before the GM call starts, with the result assigned to the page at once. The GM call then runs async as now (`Flow.ask_gm`).
   - *Cost:* about $0.0001 per line. Jev is not required: Elixir aliases alone cover the plain cases.
2. **Each part records who set it (player, GM, tweak).**
   - *Today: no.* `Agreed` is a merged map with no provenance, and tweaks sit apart in `Draft.adjustments`.
   - *Needs:* `parts: %{part => %{value, set_by: :player | :gm | :tweak, words: verbatim, turn}}` on the draft, and one write function, `Parts.put(draft, part, value, by)`. It refuses a `:gm` write over a `:player` or `:tweak` part. It is pure and testable.
   - *Stats are derived, so provenance is per input:* the leaning word, the swap or the nudge. Per-number reasons ("warrior", "+1 miner", "surly") need a breakdown from `Derive.Stats`.
   - *Cost:* zero. `Term.upgrade` fills the new field.
   - **This is the most important change after the shape itself.** It makes Slick's failures 1 and 4 impossible by construction, not by prompt.
3. **Never re-offer a declined or replaced option; no alternatives for a player-set part.**
   - *Today: prompt only.*
   - *Needs:* a `declined` id list per part. Elixir builds the chips (ordered by Jev's probabilities, minus declined and minus set parts), and the GM only writes prose. A cheap post-check scans the GM's prose for declined labels and retries once.
   - *Cost:* about zero.
4. **Off-canon words kept verbatim next to the nearest canon id.**
   - *Today: no.* The schema holds canon ids only, and the player's words live only in the chat.
   - *Needs:* `words` on the part, and a nearest-id rule: a Jev "none of these" label with the top label as the nearest, or an alias table in canon ("smith" → laborer). The alias table is a canon data change, and the "smith" question is already open in Slick's Q1.
   - *Cost:* about zero.
5. **Suggestions only from canon.**
   - *Today: partly.* `Proposal` rejects unknown ids, and the prompt lists blurbs.
   - *Needs:* the world's naming pools do **not** exist (`canon.json` has only peoples, classes and origins). Add a names file per adventure, and give the GM an allowed list of places and people (from `world/` and `npcs/`) to validate story hooks by id.
   - *Cost:* none at run time. It is content work.
6. **No turn cap, no offer to settle; if the spend cap is hit the page stays editable and Begin works.**
   - *Today: no.* The 24-line cap (`Conversation.closed?`), the "last line, you must accept" prompt rule and the fixed "resting" line.
   - *Needs:* delete the cap and rule 6. Rely on the per-draft spend cap. Send the state plus the last few lines instead of the whole history, so a long session stays flat (about $0.002 per line, about $0.25 for 100 lines). Editing and Begin must not depend on the GM call (they don't, once the gate is gone).
7. **Saved after every turn and every edit.**
   - *Feasible as is:* `Keep.store` saves the player line before the GM is asked, then the answer, then each tweak.
   - *Needs one thing:* edits must be allowed while the GM is thinking (today tweaks are disabled then). The GM's late result must merge into the current parts through `Parts.put` and not overwrite them, with a turn stamp.
8. **Begin fills blanks and shows the page once more.**
   - *Today: no.* `Begin.run` returns `:not_agreed` without the agreed core.
   - *Needs:* a `Fill.complete(draft)` step. Defaults are Elixir (seeded picks, the Derive defaults for stats and OCEAN) and one text call for look and story if blank. The UI shows the page and then Begin.
   - *Cost:* at most about $0.003, once.

## 7. Case's non-blocking #726 notes, as rebuild items

1. **The adjustments list is unbounded.** `Draft.adjustments` is an event log: each tap appends, and a swap and its undo are two entries, replayed on every derive. Rebuild: store the net per-stat delta and per-trait offset (at most 6 + 5 entries) with `set_by: :tweak`, or compact cancelling pairs on append.
2. **The base stat can reach 2 before the race bonus.** `Adjustments.swap/3` checks only the final range (`final(from) − 1 ≥ 3`), and `Checks.stat_ranges/1` also checks only final stats. With a +1 race modifier a base of 3 can go to 2, below the point-buy minimum (3) the rules define for the base. Rebuild: state the rule once and check both the base range and the final range.
3. **Dropped tweaks are lost for good.** `Tweaked.settle/1` removes an illegal tweak from the draft permanently, with a one-line note. A later leaning change that would make it legal again can't bring it back. Rebuild: keep it as a parked part with its reason, retry on every derive, and let the player restore or discard it.

## 8. Order I would build, if told to (not started)

1. Parts and `Parts.put` (provenance, declined, words).
2. Elixir alias extract, and the page rendering from parts.
3. Jev extract with the Elixir fallback.
4. A prose-only GM call with the state in the prompt, then the cap removal.
5. Fill-on-Begin, with the three #726 items folded into the tweak store.

Open items for Fredrik or Case:

- Is the Jev intent key set on the prod app?
- Does Tin Valley get a smith past (alias or new origin)?
- Do we add naming pools to the canon?
- Do we set the per-draft spend cap env vars once the turn cap goes?
