# MUD-speak set (#974)

Lines that players type in MUD style, for the live free-text read:
`TalesForge.Game.Chronicle.Talk.player/3`. Jev picks one line of the scene's
catalogue (`Allowed.commands/3`), or none. The set is in its own file and its
own split, `mud_speak`, apart from `tune`, `holdout` and `history`.

Run it (it needs `TYPESAFE_INTENT_PLAYTEST_API_KEY`; one Jev call for each
row that does not start with `'` or `/`):

    MIX_ENV=dev mix intent.eval --fixture test/fixtures/intent_eval/mud_speak/items.jsonl \
      --split mud_speak --readers chronicle --cache tmp/jev-cache

`--cache tmp/jev-cache` makes a second run free while the requests stay the
same. The report gives the accuracy overall and for each shape, and a list
of the misses. CI does not run it.

## Row format

The row format of `test/fixtures/intent_eval/`, with one new gold field:

- `id`: `ms-<shape prefix><nn>`, unique.
- `source`: `handwritten`, or `playtest` for a tester's line.
  `subsource`: `mud_speak`.
- `category`: the shape (below). `split`: `mud_speak`.
- `context`: the scene. `location_id`; `present_npcs` (`id`, `name`,
  `role`); the player's `inventory`, `coins` and `character_name`;
  `recent_turns`; `last_narration`; and optional `open_offer` (`giver`,
  `giver_name`, `price`, `items`).
- `text`: the typed line.
- `gold.command`: the catalogue line as `Allowed.commands/3` writes it (for
  example `/say`, `/give rations`, `/ask about busy_nights`), or `"none"`.
  Since #977 the catalogue leaves the person out of the lines of `/ask`,
  `/buy`, `/give`, `/sell` and `/say`. The code fills the person.
- `note`: the date, and the scene or the tester's words.
- `labeller`, `reviewed`.

The reader builds the scene with the real Tin Valley start
(`TalesForge.Ops.Eval.Scene`): every pack NPC with its stock and hooks, at its
start place. The NPCs of `present_npcs` and the player are at `location_id`.
An `open_offer` is an open offer from the giver to the player, so `/accept`
and `/decline` are in the catalogue. A short yes or no to an open offer is
read in Elixir, with no Jev call (#977). The stock comes from the pack, not from
the row.

## Shapes and their expected result

| Shape | Examples | Expected |
|---|---|---|
| `plain_speech` | `Good evening, mam`, `Hello` | `/say` |
| `quote_speech` | `'evening`, `"Hello there"` | `/say`. A leading `'` goes to the parser, not to Jev. A leading `"` goes to Jev. |
| `directed_speech` | `Brenna: any bread?`, `` `Brenna hi `` | `/say` |
| `emote` | `:nods`, `:grins at Brenna` | `"none"` until `/emote` exists (0045) |
| `bare_reaction` | `nods`, `hmm`, `ok` | a gesture is `"none"`; spoken `hmm` or `ok` is `/say`; `ok` or `yes` with an open offer is `/accept` |
| `greeting`, `goodbye` | `hello`, `bye`, `waves` | `/say`; `waves` is `"none"` |
| `third_person_action` | `goes to the market square` | the matching command, else `"none"` |
| `bare_command` | `give 2 rations to brenna`, `buy ale` | the matching catalogue line |
| `typo` | `helo`, `gvie 2 rations to brenna` | what the correct line gives |

A `'` line is scored through the parser: `/say` when the engine finds a
listener, or `"none"` when the engine refuses (more than one
person here and no person named).

## Scenes

- Valley Inn, Brenna alone (`ms-*` rows with "Brenna alone" in `note`).
- Valley Inn, Brenna with Rusk and Cobb. This catalogue has 248 lines. One
  Jev pick takes at most 254. With one more item, the live pick makes no call
  and answers none.
- Market Square, Osric.
- Valley Inn, Brenna alone, with an open offer of ale.

## Add a row

1. Copy a row of the same scene and shape.
2. Give it the next free `id` of its shape.
3. Put the typed line in `text` and the expected catalogue line in
   `gold.command`.
4. For a miss from playtest (Gentry, issue #975), set `source` to `playtest`
   and put the date and the tester's words in `note`.
5. Run `mix test test/ex_tales_forge/ops/eval/mud_speak_test.exs`. It checks
   that the id is unique, the shape is known and the gold line is in the
   scene's catalogue.

Hand-write every row. Copy no third-party MUD logs (they are copyrighted).
The shapes follow the patterns of Lynn Cherny's MOO research, not her logs.
