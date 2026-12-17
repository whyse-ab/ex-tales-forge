# Decisions

One file per decision: `NNNN-short-name.md`, starting at `0001`.

Each file has:

- **Date:**
- **Decision:**
- **Why:**
- **Alternatives rejected:**
- **Link to issue/PR:**

`docs/decisions.md` is the archive up to 2026-12-09. We do not update it anymore. New decisions go here.

## Index

- [0001, Agendas not main arc](0001-agendas-not-main-arc.md)
- [0002, World moves only while playing](0002-world-moves-only-while-playing.md)
- [0003, Retellings drift, records do not](0003-retellings-drift-records-dont.md)
- [0004, NPCs broker claims](0004-npcs-broker-claims.md)
- [0005, Turn view columns](0005-turn-view-columns.md)
- [0006, Turn view diff](0006-turn-view-diff.md)
- [0007, Quoted orders count](0007-quoted-orders-count.md)
- [0008, Turn diff shows hunks only](0008-turn-diff-hunks.md)
- [0009, The engine decides, the AIs speak: three rings](0009-engine-decides-ais-speak.md)
- [0010, Three rings in detail: distance, time and the wider world](0010-three-rings-detail.md)
- [0011, Core objects: Characters, Locations, Items and Overlays](0011-core-objects.md)
- [0012, Code areas: lib follows the core objects](0012-code-areas.md)
- [0012, Relationship facts: one row per holder and target](0012-relationship-facts.md)
- [0013, Fewer files: small modules join their siblings](0013-fewer-files.md)
- [0014, Health check follows module renames](0014-health-check-renames.md)
- [0015, Perception is part of World](0015-perception-in-world.md)
- [0016, The code heat map is part of Ops.Maintenance](0016-code-heat-in-maintenance.md)
- [0017, AI is a dispatcher: the game owns prompts and meaning](0017-ai-is-a-dispatcher.md)
- [0018, The Kaizen net rule skips docs-only files](0018-net-rule-skips-docs-only-files.md)
- [0019, The area boundary check is a mix task with a shrink-only allowlist](0019-areas-check-mix-task.md)
- [0020, Goods move only through the engine: one seller rule, gifts are 0c trades](0020-goods-move-only-through-the-engine.md)
- [0021, The areas check follows module renames](0021-areas-check-follows-renames.md)
- [0022, Reading a relationship score is a public query on Characters](0022-relationships-public-in-characters.md)
- [0023, The areas check follows moved caller files](0023-areas-check-follows-moved-callers.md)
- [0024, Module names say what the thing is in the game](0024-domain-names.md)
- [0025, Facts first, prose after](0025-facts-first-prose-after.md)
- [0026, An NPC offer is a typed command](0026-npc-offer-is-a-command.md)
- [0027, Slash autocomplete is always on, and the player is the character](0027-slash-autocomplete-player.md)
- [0028, Live goods play on the fact ledger only](0028-live-goods-on-the-ledger.md)
- [0029, Starting goods come from the character definition; the word helpers are Items.Words](0029-starting-goods-from-definition.md)
- [0030, Inventory feasibility rules are data, checked in CI before play](0030-inventory-feasibility-rules-as-data.md)
- [0031, The engine is an old-school MUD; AI is for player delight](0031-mud-engine-ai-for-delight.md)
- [0032, An NPC offers each hook once, and the ledger records it](0032-hooks-told-once.md)
- [0033, A turn is a conn, and a refused or failed turn halts](0033-turn-is-a-conn.md)
- [0034, A log assertion matches its own message, never an empty log](0034-log-asserts-match-own-message.md)
- [0035, Slash commands declare their grammar; Jev's catalogue and the slash chips are generated from it](0035-commands-declare-their-grammar.md)
- [0036, mix ci runs the CI checks locally (timing replaced by 0041)](0036-mix-ci-runs-ci-checks-locally.md)
- [0037, /go moves a character by a typed command](0037-go-moves-by-command.md)
- [0038, Engine behaviour is tested as command scripts, with no AI](0038-scenario-tests.md)
- [0039, The facts-first record is the Chronicle](0039-ledger-is-the-chronicle.md)
- [0040, The turn keeps one path for room payments and the prose check](0040-turn-state-flags-removed.md)
- [0041, The full test suite runs once for each PR](0041-full-suite-once-per-pr.md)
- [0042, Self-check is always on, Jev reads catalogue v1, and the turn keeps the player's text](0042-jev-flags-removed.md)
- [0043, The turn has no world agents, and prices come from the ledger](0043-remove-world-agents-flag.md)
- [0044, The turn has no NPC reactions and no NPC dialogue memory](0044-npc-reactions-flags-removed.md)
- [0045, Player commands follow the traditional MUD core verb list](0045-core-verb-list.md)
- [0046, /say is a core verb: the chronicle books what was said (the rule for more people here replaced by 0061)](0046-say-is-a-core-verb.md)
- [0047, The old Workflow board is removed from Tales Forge](0047-workflow-board-removed.md)
- [0048, A skill action rolls one time: the skill split is removed](0048-skill-split-flag-removed.md)
- [0049, A stored eval set of MUD-speak lines checks the live Jev pick](0049-jev-mud-speak-eval-set.md)
- [0050, Jev reads free text with slot questions in one call](0050-jev-slot-questions.md)
- [0051, The turn and the GM prompt have no flags](0051-last-turn-flags-removed.md)
- [0052, Skills are passive or come from smart objects](0052-skills-passive-and-smart-objects.md)
- [0053, Asking a trader's price opens a real offer](0053-price-question-opens-an-offer.md)
- [0054, Items live in an object tree (the /look rule replaced by 0064)](0054-items-live-in-an-object-tree.md)
- [0055, Skills and checks go back to d20](0055-skills-back-to-d20.md)
- [0056, Places author their containers in the world data](0056-places-author-their-containers.md)
- [0057, Scene setups live in the pack](0057-scene-setups-live-in-the-pack.md)
- [0058, Swords of Tin Valley starts at the Valley Inn](0058-swords-of-tin-valley-starts-at-the-valley-inn.md)
- [0059, A command is a verb, slots and a time cost](0059-a-command-is-a-verb-slots-and-a-time-cost.md)
- [0060, Out-of-sight things are hidden until revealed](0060-out-of-sight-things-are-hidden-until-revealed.md)
- [0061, A /say with no target is said to the room](0061-a-say-with-no-target-is-said-to-the-room.md)
- [0062, A line to the room goes to the most likely responder](0062-a-room-line-goes-to-the-most-likely-responder.md)
- [0063, A mood tag shows only when the moods differ](0063-a-mood-tag-shows-only-when-moods-differ.md)
- [0064, Appearance on entities, and /look as a casual glance](0064-appearance-and-look.md)
- [0065, A name is a fact: the character knows a name only after a knows fact](0065-names-are-facts.md)
- [0066, /skills shows the Character tab rows, and the narrator gets each NPC role](0066-skills-and-roles-have-one-view.md)
- [0067, A / button opens the command chips, and a chip tap fills the input](0067-a-slash-button-opens-the-command-chips.md)
