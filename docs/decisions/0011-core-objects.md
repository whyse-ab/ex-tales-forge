# Core objects: Characters, Locations, Items and Overlays

- **Date:** 2026-12-12, agreed by Fredrik
- **Status:** accepted
- **Builds on:** [0010, Three rings in detail](0010-three-rings-detail.md)

## Context

The engine decides and the AIs speak ([0009](0009-engine-decides-ais-speak.md)). To do that, the engine needs a small set of core objects with one store per fact. This decision names those objects and how they relate.

## Decision

### Principle

Each fact has one store, and derived data is never stored. Anything the engine must check is structured data. Free text is only for the AIs to read.

### Held by

Every Location, Item and Character stores one parent, the thing that holds it: a Location, a Character, or a container Item. That parent is the only stored "where". A full path, like stew bowl, kitchen, inn, Tin Valley, is derived by walking up the tree.

### Characters

- Players and AI characters have the same shape. The only difference is who controls them: a player, or the engine through ring 1, 2 or 3. The ring is derived, never stored ([0010](0010-three-rings-detail.md)).
- A Character has a will, a personality (OCEAN scores, Maslow level, mood) and objectives.
- A Character always has a Location.
- Relationships and knowledge are part of the Character, stored in its Memory, which holds two kinds of entries:
  - **Facts** are structured, and the engine reads them. Examples are relationships with a direction and a score (Brenna likes Elara, Osric distrusts Brenna), known places and routes, and told-about flags (Brenna told Elara about Osric).
  - **Recollections** are free text. Only the ring 1 character AI reads them.

### Locations

- A Location is fractal: it can hold other Locations, Characters and Items.
- Not every Location holds Characters.

### Items

- An Item type is a catalogue entry with a price and, optionally, a recipe of input Items.
- An Item instance, or a stack with a count, is what exists in the world. Coins and rations are stacks, not separate objects.
- An Item always has a Location, either directly or through whoever or whatever holds it.
- Crafting from a recipe uses up the input instances. Goods are never minted from nothing.

### Overlays

- An Overlay is a world event that affects a region: a storm sweeping across the plain, a plague, an approaching army.
- An Overlay stores a centre Location and a radius. Which Locations it covers is derived, never stored. Moving Overlays also store speed and direction, as in [0010](0010-three-rings-detail.md).
- An Overlay is the truth. A rumour is a recollection in a Character's Memory. It may be wrong, or point to an Overlay that does not exist, which gives false alarms and lies for free.

## Consequences

- Buying, gifts and inventory checks work on Item instances and stacks held by Characters.
- Brenna's conversation and hooks read Memory facts, not prompt text.
- Overlays are designed now and built later. Items and Memory facts come first because the next playtest needs them.

- **Alternatives rejected:** Keep relationships as free text only (the engine could not check them without Jev). Store each coin as its own Item (stacks with a count are simpler). Store which Locations an Overlay covers (derived data, stale once it moves).
