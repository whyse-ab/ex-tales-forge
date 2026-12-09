> **Draft – awaiting Fredrik's approval**

# Tales Forge: vision

## What Tales Forge is and for whom

Tales Forge is a role-playing game with an AI game master. The player writes what the character does, in their own words. The game reads the intent, checks it against the world, and books the result before the game master narrates.

The game is a simulation, not a scripted story. The creator builds the world, its factions and its tensions, and drops the player in. What happens then comes from the player's actions and from the NPCs, who have personalities of their own. If the player does nothing, the antagonists' plans move forward. The module can be shared, but each player's game is unique.

The engine is for any RPG, not only fantasy: space opera, Victorian horror or high fantasy (Fredrik, 2026-09-13).

The core players are the first generation of RPG players, from Gen-X. Of the personas in `PRODUCT.md`, four would probably enjoy the game: Hawk (hard mode), Paul (role playing), Lotta (identification) and Lars (adventurer). Ronny (win) is the least likely.

There is no main arc with side quests. The world is populated with characters with their own agendas, and those agendas trigger events. Sometimes the player is caught up in them. Sometimes an event happens somewhere else and only reaches the player as a rumor.

The world moves only while the player is playing, because anything else would be unfair. The world does not advance while the player is away (Fredrik, 2026-09-13).

The truth lives on the server. A retelling is a claim that points at the real fact. It drifts a little, or a lot, with each hop. How much a teller distorts comes from existing traits (OCEAN, mood, agenda), not from new ones. Records do not drift when someone passes them on, but they are only as true as the person who wrote them.

The player loop is investigation, not quests: hear a rumor, doubt it, and check it with a witness or a record.

NPCs such as a bartender are brokers of claims, not quest givers. Small talk lets leads slip out. A direct ask gets the best lead fast, priced in trust or coin. The player can reach the same lead either way, so chatty players (Paul, Lotta) and blunt players (Hawk, Lars) both get what they need. When the player ignores a lead, its agenda moves on without the player.

Tales Forge is Fredrik's hobby project at Whyse AB, and it is early.

## What matters most

The long-term goal is a living town: 1,000 GameCharacters whose concerns, moods and routines go on while the player plays, including what happens out of sight.

The current order of work (Fredrik, 2026-12-09):

1. **Admin.** Today the game is a black box. Fredrik wants to drill into adventures, places, characters, memories, layouts and locations, on the Mac. Read-only is fine to start.
2. **Gameplay.** Interactions depend on what a character knows and believes, compared with the facts of the world.
3. **UI.** About 80% done. Keep what Fredrik likes, and fix only what he hits while playing.

## What we deliberately don't do

- A rail-roaded story.
- Let the game master invent game facts. The server owns money, items, prices, position and time. The game master narrates.
- Advance the world while the player is away.
- Quest markers or a central main quest.
- Call the AI for every character. Cheap rules run for everyone. The AI runs only for characters in the player's scene, and when a threshold crossing becomes a story event.

## Engineering bar

Easy To Change (ETC) is the north star. The full list is in [docs/principles.md](principles.md). Use the gap questions in [Goal: a living town](goal-living-town.md) when you review a design or a PR.
