# History set (A3)

Items for judging how much history Jev needs. They are in their own split,
`history`, apart from `tune` and `holdout`. The labels (`gold`) are empty:
Case labels first, then the N arms run.

Run it:

    MIX_ENV=dev mix intent.eval --fixture test/fixtures/intent_eval/history/items.jsonl \
      --split history --readers jev --window 1

Until `gold` is filled, the scores in the report mean nothing; read the dump.

## Source

Games on production, read through the read-only debug endpoint
(`/internal/debug/sessions`). Each item holds up to 10 prior exchanges
(`exchanges`: the player's line and the GM reply) and `open_offer`. The
endpoint keeps no state per turn, so location, the NPC who is present, her
stock and the player's pack are the start of the game. The character is
"the traveller". The playtest app is stopped, so it adds no items.

| Session | Items | Prior exchanges |
|---|---|---|
| c716026a (Gorim, the named check) | 4 | 0, 1, 2, 3 |
| 82797e6c | 8 | 0 to 7 |
| 2d9f84b4 | 2 | 0, 1 |
| 29548e8a | 1 | 0 |

Two other sessions with the same one-turn probe were left out as duplicates.
