# History set (A3)

Items for judging how much history Jev needs. They are in their own split,
`history`, apart from `tune` and `holdout`. Case labelled the gold (2026-12-08).
Two items that repeated tune items are out (179f1a64 t12 = tune r131,
7aa51c61 t6 = tune r004): 48 items remain.

Run it:

    MIX_ENV=dev mix intent.eval --fixture test/fixtures/intent_eval/history/items.jsonl \
      --split history --readers jev --window 1


## Source

50 items. Each holds up to 10 prior exchanges (`exchanges`: the player's
line and the reply; the latest scene counts as an exchange, as in the live
window) and `open_offer`. The character is "the traveller". No email, link or
real name is in them.

1. **Production** (15 items, read through the read-only debug endpoint):
   sessions c716026a (the Gorim named check), 82797e6c, 2d9f84b4 and 29548e8a.
   The endpoint keeps no state per turn, so their location, present NPC, stock
   and pack are the start of the game. Gorim T3 has its real `open_offer`.
2. **Playtest dump of 2026-12-02** (35 items, restored to a local database,
   read only; the playtest app stayed stopped): bot-played games, one or two
   items per game, picked at random (seed 7) in groups: buy words, moves, speech,
   other, with a third of them at 10 prior exchanges. Sessions that
   repeat the same first line are left out as probes. Location is as of the
   turn, from the stored move events. The dump keeps no stock, pack, coins or
   open offer per turn, so those are the pack defaults for that place
   (`open_offer` is empty).

Prior exchanges: 40 items have 3 or more, 13 have 10.

| Session | Items |
|---|---|
| 82797e6c | 8 |
| c716026a | 4 |
| 2d9f84b4 | 2 |
| 29548e8a | 1 |
| 1e2c0383 | 2 |
| ead76238 | 2 |
| 02b3438e | 1 |
| 0fb8bb0e | 1 |
| 179f1a64 | 1 |
| 1fd5480d | 1 |
| 2dcb9b40 | 1 |
| 34a1920b | 1 |
| 3712337e | 1 |
| 3e3446c7 | 1 |
| 4bc2c460 | 1 |
| 54e276c4 | 1 |
| 55a76b4f | 1 |
| 566daedf | 1 |
| 5ea3c131 | 1 |
| 7091e7e0 | 1 |
| 7146bb88 | 1 |
| 731c7c71 | 1 |
| 78eaa7c2 | 1 |
| 7aa51c61 | 1 |
| 7c4296ce | 1 |
| 8b86def6 | 1 |
| 8d65303d | 1 |
| 9a6c12e2 | 1 |
| 9eb8251d | 1 |
| a068f636 | 1 |
| a1bed2f5 | 1 |
| c3c62422 | 1 |
| eeaeb23f | 1 |
| f01bcd0a | 1 |
| f598742a | 1 |
| f720d990 | 1 |
| fc595c1d | 1 |
