# A command is a verb, slots and a time cost

- **Date:** 2026-12-16, Bobby, issue 995
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 995)
- **Builds on:** [0035, Slash commands declare their grammar](0035-commands-declare-their-grammar.md), [0045, Core verb list](0045-core-verb-list.md), [0050, Jev reads free text with slot questions in one call](0050-jev-slot-questions.md), [0054, Items live in an object tree](0054-items-live-in-an-object-tree.md)

## Decision

- A command is one struct, `TalesForge.Game.Chronicle.Command`: the verb, the actor, the slots `who`, `what`, `where`, `about` and `words`, and `input`, the words as typed.
- The grammar arguments map to slots: `person` to `who`; `item`, `count_and_item` and `item_or_coins` to `what`; `place` to `where`; `hook` to `about`; `words` to `words`.
- The slots hold the ids of things in the world. The slash parser and `Talk.Read` resolve the words in one place, `Command.new/3`. A word that names nothing stays as typed, so the command module refuses it with the reason it gave before. `where` keeps the place words, because `/go` reads the way out, the aliases and the spots of the room from them.
- The `typed` field keeps the slot words as they were typed or answered, so a refusal names the words the player used, and the command line keeps the case of an answered item.
- `Commands.parse/2` takes the actor and the input and returns `{:ok, %Command{}}`, `{:clarify, reason}` or `:error`. `Talk.Read` builds the `Command` from the slot answers of Jev. `Read.line/2` and `Commands.Say.with_words/2` are gone.
- `Chronicle.decide/2` takes `{:command, %Command{}}` and `{:resolve, %Command{}}`. It takes no typed words. Each command module's `run/3` reads the slots. `said.command` holds the `Command`.
- `Command.line/2` is the one rendering of a `Command` to its command line. The eval compares this line with the gold line, and never parses it again. The gold lines do not change.
- The turn of `/ask` plays `Command.line/2`. The turn of `/say` plays the same line with the words said, as before, because the play page shows the line of the turn as the player's text. The eval gold line of `/say` has no words.
- `Commands.booked/3` is the one place that decides the chronicle tick: at least 1 tick for a booked command, the route ticks for `/go`, and no tick for a refusal, a clarify, or speech with no command.
- Hobby mode: the `Command` replaces `{module, args}` and the assembled command string in one PR. There is no flag and no parallel path.
