# Vocabulary

This file is the one list of Tales Forge domain words. Each concept has one word.

## Rules

- New code uses these words.
- When you introduce a new domain concept, add it to this file in the same PR.
- Existing code changes to these words step by step. Change a name when you touch that area, or when you remove a real duplicated concept. Do not run mass rename sweeps.

## World

| Word | Meaning | Avoid |
|---|---|---|
| `world` | The whole setting of the game: its places, characters and things. | |
| `adventure` | An authored story that a player can start, such as Swords of Tin Valley. | `pack`, `campaign` |
| `place` | A spot in the world that holds characters, items and other places. | `location`, `room`, `area` |
| `route` | The way from one place to another. | `exit`, `path` |

## Characters

| Word | Meaning | Avoid |
|---|---|---|
| `player` | The human who plays the game. | |
| `character` | A being in the game with the same data and rules. A human or the system gives its intentions. | `npc`, `person`, `people`, `persona`, `actor`, `cast`, `roster` |
| `stranger` | A character that the player character knows by appearance only, not by name. | |
| `psyche` | The mind of a character: its OCEAN traits, Maslow level and concerns. | |
| `appearance` | What others can see of a character, place or item. | |

## Things and trade

| Word | Meaning | Avoid |
|---|---|---|
| `item` | A thing in the world, such as a sword, a key or a bowl of stew. | `object`, `goods`, `wares`, `stock` |
| `inventory` | The items that a character carries. | |
| `offer` | A proposed trade that waits for the other side to accept or decline. | |
| `coin` | The money of the game. | `money`, `currency` |

## Play and history

| Word | Meaning | Avoid |
|---|---|---|
| `game` | One play of an adventure by one player. | `session`, `tale` in code |
| `turn` | One player input and the engine's response to it. | `exchange`, `round`, `message` |
| `chronicle` | The append-only record of what happened in the world. | `ledger`, `history`, `transcript` |
| `fact` | One structured piece of game truth that the engine reads. | |
| `command` | A typed action: a verb, its slots and its time cost. | |
| `goal` | What a character or a front wants to reach. | `mission`, `quest` |
| `scene` | A stretch of play in one place with the characters present there. | |

Decision: [0074, Domain vocabulary](decisions/0074-domain-vocabulary.md).
