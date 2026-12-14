# Tales Forge in three parts: UI, Gameplay, Admin

By Case, 2026-12-09, from a survey of `ex-tales-forge` main `2c6a9b98`. Fredrik agreed the content on 2026-12-09 at 07:58 Stockholm.

Fredrik's split:
- **UI:** about 80% done. He likes the layout, colours and feel.
- **Admin:** nowhere near what he needs. He wants to drill into adventures, places, characters, memories, layouts and locations. Today the game is a black box.
- **Gameplay:** interactions depend on what a character knows and thinks, compared with the facts of the world.

Fredrik (2026-12-09): admin is used on the **Mac**, with a lot of screen space, until the work is automated or agentic. **Read-only is fine to start.**

Order: **Admin, then Gameplay, then UI.** Admin comes first because it is how Fredrik can see the game well enough to guide the gameplay work.

## What exists today (survey)

### 1. Admin and internal surfaces
- Admin pages (`lib/ex_tales_forge_web/router.ex`, scope `/admin`): Dashboard, Game sessions (`/admin/play/sessions`, `/:id`, `/:id/characters`, `/:id/characters/:character_id`, `/:id/turns`), Players, Session-versus-canon review (`/admin/founders/canon-review`), Playtest runs, Costs, Code heat, LiveDashboard.
- **Auth:** GitHub sign-in for members of the `ADMIN_GITHUB_TEAM` team (`RequireTeamMember` plug plus `AdminLive.Hooks :require_team_member`). The admin email is kept as `:admin_email`. There is no separate "founder" role; a team member is a founder.
- **Debug API:** `GET /internal/debug/sessions?character=` and `/sessions/:id` (`GameDebug`, `GameDebugController`), bearer token `TALES_FORGE_DEBUG_TOKEN`. It returns turns (player text, narrative) and the Jev read cut to `action`, `top2`, `band`, plus `open_offer`, `npc_memory` and the characters' coins and pack **now**. It says itself that coins and inventory are not stored per turn.
- **No `/internal/board` route** in this repo (the board was retired).
- **Existing admin is editable:** session show has a `world_state` JSON editor, and character show edits NPC runtime. For the read-only inspector we add new pages instead of reusing these forms.
- **Width:** the admin shell (`Layouts.admin`) is capped at `max-w-6xl`, or `max-w-7xl` with `wide`. For a Mac with lots of screen space we need a full-width option.
- **Useful existing reader:** `Playtest.CharacterChanges` builds start-versus-end and a per-turn timeline from stored events. It is playtest-only but can be reused.

### 2. Data behind each drill-down target
| Target | Where it lives | Persisted? | How to fetch |
|---|---|---|---|
| Adventure | Pack files in `priv/adventures/<id>/` (adventure.md, world/, npcs/, fronts/, grids/); `game_sessions.world_state["adventure_id"]` | Files in the repo; the session stores only the id | `TalesForge.World.Pack`, `Locations.Pack` |
| Game session | `game_sessions` (`Schemas.GameSession`): name, status, `world_state`, owner | Yes, current state only | `Admin.get_session!` |
| Turn | `turns` (`Schemas.Turn`): `turn_number`, `player_action` (player text), `narrative` (GM reply), `mechanical_resolution` (roll, outcome, notes), `thought` | Yes | `Admin.list_turns` |
| Outcome ("what moved") | `session_events` kind `turn.outcome`: actions (type, handler, accepted/rejected, reason), player coins before/after, items gained/lost, clock before/after, location from/to | **Only if `TURN_OUTCOME_RECORD=on` (default off).** Events carry a world tick, no turn number | Query by session and tick |
| Jev intent | `ai_calls` purpose `turn.intent`: `meta` has band, action, target, top2, confidence, safety, clarify candidates; has `turn_number` | Yes | Query `ai_calls` by session and turn number |
| GM reply (raw JSON) | `session_events` kind `gm_reasoning`: `gm_reply`, `turn_number`, tick | Yes | `GMReasoning.list_for_session` |
| GM input (prompt) | Built per turn in `Turn.Prompt.build`; `ai_calls` step rows `turn.prompt` hold timing only | **No, lost** | Only by replaying the turn |
| Rules fired | Premise findings as `player.false_premise` events; prose check as `turn.prose_mismatch`; step timings in `ai_calls` (`turn.rules`, ...) | Partly: timings always; findings only if stored as events | Events by tick |
| Places / locations | Pack `world/*.md` and place tree in `world_state["locations"]`; the `locations` table was dropped (2026-10-07) | Session copy in `world_state` | `world_state["locations"]` |
| Layouts / grids | `priv/adventures/tin_valley/world/grids/<scale>/<id>_z<z>.txt` plus `world/legends/<scale>.json`; positions in `world_state["positions"]` (grid_id, cell, facing) | Files plus current positions | `Locations.Pack.grids/1` |
| Characters | `characters` (`Characters.Schemas.GameCharacter`): sheet, skills, coins, OCEAN (embedded), `maslow_level`, mood, relationships, `runtime` (memories, concern, reaction) | Yes, current state only | `GameCharacter.Rows` |
| NPC memories | Two stores: `characters.runtime["memories"]` (newest 20) and `character_memories` rows (tier, about, weight, **belief**, linked `session_event_id`) | Yes | `MemoryLog.recall`, `Memories` |
| Intentions | `TalesForge.Intention` structs, applied in the turn | **No, not stored** as intentions | Only their effects (mood, memories, concern) |
| Fronts | `front_instances`: definition and `runtime_state` (clocks) | Yes, current state only | `Fronts.list_all` |

**Linking turns to events:** `ai_calls` and `gm_reasoning` carry a turn number. Other `session_events` carry only the world tick. Since clarify turns and refused moves cost 0 ticks, **several turns can share one tick**, so events cannot always be tied to one turn.

### 3. Knowledge model: do beliefs need their own model?
There is a start, but no split between "true" and "believed":
- **World facts** are spread out: the pack texts, `world_state["locations"]`, fronts' `public_facts` (`Perception`), and the world-agents prototype (`priv/adventures/tin_valley/world_agents.json`, `WORLD_AGENTS=on`, default off).
- **What a character knows or believes:** `character_memories` rows with `about` ids, tier, weight and a `belief` text written by compression (Jev), which "can be wrong" (schemas/character_memory.ex). Plus `runtime["memories"]` in the NPC row.
- No rumour model, no source ("heard from"), no per-fact truth flag.

**Answer to the riskiest assumption:** beliefs do not need a new store from scratch. `character_memories` already holds per-character memories with a belief that can be wrong and links to the event. What is missing is (a) one list of world facts to compare against, and (b) structure on the belief (what it is about, source, true or false). The inspector (A3) should show memories and facts side by side first, so we can see whether the existing rows are enough before G1/G2 build anything.

### 4. One-turn autopsy for Gorim c716026a
| Autopsy part | Stored? |
|---|---|
| Player text | Yes: `turns.player_action` |
| Jev read (band, action, top2, clarify candidates) | Yes: `ai_calls` `turn.intent` by turn number. The Jev **input** (window) is not stored |
| Rules fired | Partly: `mechanical_resolution` (roll, outcome, notes). Premise and prose findings only as events keyed by tick. Handler only in `turn.outcome` (flag) |
| What moved | Player coins/items/clock/location in `turn.outcome` (**flag, default off**). NPC purses and packs: not per turn. Tick of the turn: in `gm_reasoning` |
| GM input | **Lost** |
| GM output | Yes: `turns.narrative` and `gm_reasoning.gm_reply` |
| Links to place and characters | Yes for **now**: current `world_state` location and `characters`. The place at that turn: only from `turn.outcome` location or travel events |

So an autopsy can be built today from stored data for player text, Jev read, GM output, and rolls. GM input is lost, and "what moved" is incomplete unless the outcome record is on. A small "record the turn" slice (below) fixes that for future turns; past turns cannot be recovered except by replay.

## Data you can drill down through

```mermaid
flowchart LR
  ADV[Adventure pack<br/>priv/adventures/id] --> S[Game session<br/>game_sessions]
  ADV --> PL[Places<br/>world/*.md, world_state.locations]
  ADV --> GR[Layouts / grids<br/>world/grids + legends]
  S --> T[Turn<br/>turns: player text, GM narrative, roll]
  S --> C[Characters<br/>characters: sheet, coins, pack, OCEAN, Maslow, mood]
  S --> F[Fronts<br/>front_instances: clocks]
  T --> J[Jev read<br/>ai_calls turn.intent]
  T --> R[GM raw reply<br/>gm_reasoning event]
  T --> O[Outcome: what moved<br/>turn.outcome event, flag]
  T -. not stored .-> P[GM prompt]
  C --> M[Memories<br/>character_memories incl. belief]
  C --> POS[Position<br/>world_state.positions]
  POS --> GR
  PL --> POS
  M -. compare .-> WF[World facts<br/>pack, fronts public_facts]
```

## Epics

### Admin (first)

**A1 Turn autopsy (smallest test)**
- Goal: one page for one turn that shows player text, Jev read, rules fired, what moved, GM output, and links to the place and the characters present. Wide layout for the Mac, read-only, behind the existing admin GitHub-team auth.
- First slice: `/admin/play/sessions/:id/turns/:n` for Gorim c716026a. Read `turns`, `ai_calls` (`turn.intent`), `gm_reasoning`, and `session_events` at that tick. Mark clearly what is missing (GM input, and outcome if the flag is off).
- Done check: Fredrik opens Gorim T1, T3 and T4 and can say for each why the NPC asked a question, without asking a bot.

**A1b Record the turn (small data slice, needed for a full autopsy)**
- Goal: every future turn stores what the autopsy needs, keyed by turn number.
- First slice: store a turn number on the turn's `session_events`, store the full GM prompt with every turn, and set `TURN_OUTCOME_RECORD = "on"` in `fly.toml` `[env]` in the same code PR.
- Done check: for a new turn, the autopsy shows every row in the table in section 4, with no "lost".

**A2 Explorer with drill-down**
- Goal: start at adventures, open a session, its turns, places, layouts and characters, with links both ways.
- First slice: adventure → sessions → turns list → A1 autopsy; place page with its grid drawn and who is there now; character page with sheet, purse, pack, OCEAN, Maslow, mood, memories.
- Done check: from any page, Fredrik reaches any linked place, character or turn in one click, read-only.

**A3 Knows-versus-true view**
- Goal: for one character, side by side: what it remembers or believes, and what is actually true.
- First slice: one NPC in Gorim's session (Brenna): `character_memories` (with belief) next to pack facts and fronts' public facts.
- Done check: we can tell whether `character_memories` is enough for beliefs, and decide G1/G2 from that.

**A4 "This is wrong" notes**
- Goal: Fredrik marks a turn or a fact as wrong; it becomes an eval item or a card.
- First slice: a note button on the autopsy page that saves a row (session, turn, text, who). Export to the intent eval format (`test/fixtures/intent_eval/*.jsonl`) by hand.
- Done check: a note from Fredrik shows up as an eval item draft without a chat round.
- Note: this writes a new note row, not game data.

**A5 Editing (later)**
- Goal: fix authored data or a session from admin.
- First slice: none until A1–A3 are used. Keep separate from read-only pages.
- Done check: to be set later.

### Gameplay (second)

**G1 World facts**
- Goal: one place that says what is true in the world.
- First slice: inventory of today's fact sources (pack, `world_state`, fronts' public facts, world agents) and pick one, guided by A3.
- Done check: one reader function returns the facts for a place or person.

**G2 Beliefs**
- Goal: each character's beliefs, with what they are about and where they came from.
- First slice: check whether `character_memories.belief` plus `about` covers it; extend only if A3 shows a gap.
- Done check: for one NPC we can list its beliefs and mark each true or wrong.

**G3 Belief-driven interactions**
- Goal: an NPC answers from what it knows, can be wrong, and rumours spread.
- First slice: one case from play (for example Osric questions) where Brenna answers from her memories.
- Done check: an eval item shows the answer follows the NPC's belief, not hidden truth.

**G4 Intent reading (under way)**
- Clarify turns cost zero ticks.
- Front clocks hold on zero-tick turns.
- Inner thought read as observe (item 10): plan first.
- Scenery NPCs (Gorim T4 interact).
- Done check: history-48 and tune eval with no regression on Gorim lines.

**G5 Invariants**
- Goal: nothing created or destroyed; refused and clarify turns cost no time; fronts hold on zero-tick turns.
- First slice: keep the invariant tests already on main, including the clarify-clock and front-clock tests.
- Done check: invariant tests green in CI.

**G6 Experienced time**
- Origin: Fredrik's idea from 2026-12-09, that experienced time grows with memories.
- Goal: a turn's game time comes from how much the player character took in, not from the type of action.
- Rule:
  - Game time = active wall time × intensity. With little happening, intensity is 1, so about 15 real minutes equals 1 tick. With many intense conversations, intensity rises toward 3, so 15 real minutes becomes about 45 game minutes, or 3 ticks.
  - Intensity is a function of memory accumulation, as a rate: `intensity = min(3, 1 + k × new memories / active minutes)`. k is the one tuning knob.
  - Count only the player character's memories, since it is his experienced time. NPC memories of the same scene would count it twice. Count memory records with their weight, not text length, so time does not follow how talkative the memory writer is.
  - Away from the keyboard: active time stops after a few minutes with no input, and the world waits.
  - Actions with their own duration, such as travel and sleep, keep a fixed cost. Intensity applies only to talking and looking.
  - Refused and clarify turns still cost 0 time. That rule takes priority.
  - Front and plot clocks follow game time and need no rule of their own.
  - Shape: a pure function that takes active time and the turn's new memories and returns ticks.
- First slice: run it offline over the `gentry_v353` replay and Fredrik's Gorim game, and check that the result looks plausible (a long conversation comes to about an hour, a greeting to about a minute) before any change in play.
- Done check: the replay curve has been reviewed with Fredrik, and k has been chosen.

### UI (last)

**U1 Polish as needed**
- Goal: keep what Fredrik likes; fix only what he hits while playing (for example typing quotes on mobile).
- Done check: no open UI complaints from his own play.

## Decisions (2026-12-09)

- **GM prompt:** store the full GM prompt with every turn. This is Case's default and easy to change; rebuilding the prompt later by replaying would only be approximate.
- **"What moved":** turn `TURN_OUTCOME_RECORD` on in prod (Fredrik's choice, 07:58). It is set in `fly.toml` `[env]` in the A1b code PR, not by hand on Fly.
