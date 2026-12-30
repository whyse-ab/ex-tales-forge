# Vocabulary

This file is the one list of Tales Forge domain words. Each concept has one word.

## Rules

- New code uses these words.
- When you introduce a new domain concept, add it to this file in the same PR.
- Existing code changes to these words step by step. Change a name when you touch that area, or when you remove a real duplicated concept. Do not run mass rename sweeps.

### Boundaries

The **Lives in** column marks where each avoided synonym exists today, so you know the cost of renaming it:

- **DB**: a live Ecto schema table or column name (needs a migration to rename; dropped tables are omitted).
- **Data**: an adventure file key or path under `priv/adventures/**`, or a URL route in `router.ex` (needs a data or route change).
- **Code**: only module, function, variable or doc names (safe to rename when you touch the area).

Rename **DB** and **Data** names in a separate issue per name, not as a sweep.

## World

| Word | Meaning | Avoid | Lives in |
|---|---|---|---|
| `world` | The whole setting of the game: its places, characters and things. | | |
| `adventure` | An authored story that a player can start, such as Swords of Tin Valley. | `pack`, `campaign` | **Code** (`campaign` also in adventure prose only) |
| `place` | A spot in the world that holds characters, items and other places. | `location`, `room`, `area` | `location`: **DB** `characters.location_id`, `scenes.location_id`, `scenes.location_name`, `session_events.location_id`; **Data** front-matter `starting_location_id`, `default_location_id`, JSON `location_id` in adventure files; **Code**. `room`: **Data** `world/grids/room/`, `world/legends/room.json`; **Code**. `area`: **Data** JSON `"area"` in front files; **Code**. |
| `route` | The way from one place to another. | `exit`, `path` | `exit`: **Data** `exits:` front-matter in place files; **Code**. `path`: **Code**. |
| `entrance` | The cell on a parent place's grid where a child place starts. A character steps on it to go into the child place. | `child door`, `child_doors` | **Code**. |
| `plot depth` | How much story a place holds, in bands `deep`, `medium` and `shallow`: characters with concerns, hooks that point on, and live fronts that push back (decision 0097). | | |

## Characters

| Word | Meaning | Avoid | Lives in |
|---|---|---|---|
| `player` | The human who plays the game. | | |
| `character` | A being in the game with the same data and rules. A human or the system gives its intentions. | `npc`, `person`, `people`, `persona`, `actor`, `cast`, `roster` | `npc`: **DB** `turn_records.npc_purses`; **Data** `initial_present_npc_ids`, JSON `"npc_hooks"`, folders `priv/adventures/*/npcs/`; **Code**. `persona`: **DB** `playtest_runs.persona`, `persona_calls`, `persona_ms`, `persona_input_tokens`, `persona_output_tokens`, `persona_cost_micro_usd` (playtest tooling, not game data); **Data** route `/internal/product/persona-scores`; **Code**. `actor`: **DB** `session_events.actor`; **Code**. `people`: **Data** JSON `"move_people"`, `"people_memories"` in front files; **Code**. `person`, `cast`, `roster`: **Code**. |
| `stranger` | A character that the player character knows by appearance only, not by name. | | |
| `psyche` | The mind of a character: its OCEAN traits, Maslow level and concerns. | | |
| `mind` | The per-turn loop of a character that updates trust, mood and posture and picks one strategy from structured turn facts (decision 0116). | | |
| `trust` | A signed score (`-1.0` to `1.0`) that records how much one character trusts another. It drops sharply on pressure or hostility and recovers slowly on polite or helpful turns (decision 0116). | | |
| `mood` | The current emotional state of a character, from a closed set (`calm`, `warm`, `guarded`, `tense`, `cornered`, `angry`, `resigned`), updated by its mind loop (decision 0116). | | |
| `strategy` | The single social move that a character's mind picks for a turn, from a closed set (`deny`, `deflect`, `obfuscate`, `stall`, `test`, `threaten_quietly`, `bargain`, `confess`, `leave`), for CharacterVoice to play (decision 0116). | | |
| `tell` | A small physical or verbal sign that shows a character's inner state in prose and body language, with no numbers or labels (decision 0116). | | |
| `appearance` | What others can see of a character, place or item. | | |
| `posture` | A data-driven shift of a character's Maslow level, concerns and stance. The engine picks it from the optional `postures` list of the character definition by live Chronicle facts (decision 0115). | | |
| `stance` | The sentence of a matched posture that says how the character acts in that posture. | | |

## Things and trade

| Word | Meaning | Avoid | Lives in |
|---|---|---|---|
| `item` | A thing in the world, such as a sword, a key or a bowl of stew. | `object`, `goods`, `wares`, `stock` | `stock`: **Data** JSON `"stock"`, `"stock_in"` in adventure files; **Code**. `object`, `goods`, `wares`: **Code** (`goods`, `wares` also in adventure prose only). |
| `inventory` | The items that a character carries. | | |
| `offer` | A proposed trade that waits for the other side to accept or decline. | | |
| `coin` | The money of the game. | `money`, `currency` | **Code** |
| `exchange` | One atomic transfer of items and coins between two holders. Each holder is a character, a container or a place. Both holders must hold what they give and be in the same place (decision 0132). | | |

## Play and history

| Word | Meaning | Avoid | Lives in |
|---|---|---|---|
| `game` | One play of an adventure by one player. | `session`, `tale` in code | `session`: **DB** tables `game_sessions`, `session_events`, column `game_session_id` (in `turns`, `turn_records`, `scenes`, `front_instances`, `characters`, `session_events`, `ai_calls`, `playtest_runs`, `canon_decisions`), column `character_memories.session_event_id`; **Data** routes `/play/sessions`, `/play/sessions/:id` (and child routes), `/internal/debug/sessions`, `/internal/debug/sessions/:id`; **Code** `SessionLive.*`. `tale`: **Code**. |
| `turn` | One player input and the engine's response to it. | `round`, `message` | **Code** (`round` also in adventure prose only) |
| `chronicle` | The append-only record of what happened in the world. | `ledger`, `history`, `transcript` | `ledger`: **Data** folder `priv/adventures/crossroads_ledger/`; **Code**. `history`, `transcript`: **Code**. |
| `fact` | One structured piece of game truth that the engine reads. | | |
| `command` | A typed action: a verb, its slots and its time cost. | | |
| `goal` | What a character or a front wants to reach. | `mission`, `quest` | **Code** (`quest` also in adventure prose only) |
| `scene` | A stretch of play in one place with the characters present there. | | |
| `search` | The player action (`/search`) that looks for hidden things in the current place. It is a contested `Observe` on the `hidden` and `revealed` facts (decisions 0060 and 0138). | | |
| `hiding spot` | The optional place words on the `hidden` fact of a hidden thing, such as "behind the bar", with an optional difficulty. A targeted search compares the player's words with it. | | |
| `errand` | A character sent to a fixture by Elixir. Elixir books an `errand` fact when the character agrees ([decision 0158](decisions/0158-inn-channel-errand-protocol.md)). | | |
| `reached` | The Chronicle fact recording that a character arrived at the fixture of their errand ([decision 0158](decisions/0158-inn-channel-errand-protocol.md)). | | |
| `conversation` | An off-game talk between two characters, run from admin to tune character setups and prompts (decision 0144). | | |
| `scenario` | The place and brief situation that frame a conversation (decision 0144). | | |
| `setup` | One character's starting state for a conversation: its character data, its goal, and an optional direction (decisions 0144, 0146). | | |
| `setup version` | A named variant of two characters' setups for one scenario, holding each character's goal and optional direction apart from the adventure files (decision 0146). | | |
| `direction` | An optional short text in a setup version that tells a character how to speak and act in a conversation (decision 0146). | | |
| `round` | Two off-game conversations of the same scenario and pair of characters, played with two different setup versions for blind comparison (decision 0146). | | |
| `comparison` | The admin's blind choice between the Left and Right conversations of a round: Left, Right, or Both are bad, with an optional note (decision 0146). | | |

Decision: [0074, Domain vocabulary](decisions/0074-domain-vocabulary.md).
