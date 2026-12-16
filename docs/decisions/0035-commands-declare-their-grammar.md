# Slash commands declare their grammar; Jev's catalogue and the slash chips are generated from it

- **Date:** 2026-12-15, Bobby, issue 937
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 937)

## Decision

- Each slash command is a module under `TalesForge.Game.Ledger.Commands`. It declares its grammar (`grammar/0`: verb, aliases, arguments with their types, the preposition before each argument, one line of help). It reads words with `parse/1` and checks them with `run/3`.
- `Commands.all/0` is the one registry. The parser, Jev's menu (`Allowed.commands/3`, slot questions since 0050) and the slash chips (`Layers.Stack`) all read it. No other list of verbs exists.
- The grammar uses prepositions, not flags: `/sell 2 rations to brenna`, `/ask brenna about osric`. Never `--to`.
- A known verb with a missing or unclear argument gives `{:clarify, %{verb, argument, problem, given}}`. `problem` is `:missing` or `:unclear`. The engine books nothing and uses no tick. The LLM voices the question in character from the player's words, the help of the verb and the argument.
- An unknown verb is still the refusal "unknown command".

## Why

- One definition of the MUD language makes the code easy to change (ETC): a new command is one module, and it shows up in the parser, the chips and Jev's catalogue.
- A defined language lets Jev turn words into commands with more accuracy, and lets the question for a gap name the exact argument.
- Plain English prepositions keep the gap that Jev has to bridge small. The classic MUDs do the same.
