# The innkeep lets a room for the night as served stock

- **Date:** 2026-12-18, Bobby, issue 985
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 985)
- **Builds on:** [0053, A seller's offer comes from the engine](0053-price-question-opens-an-offer.md)

## Decision

- The innkeep of the Valley Inn has a room for the night in her stock: `room_night`, named "Room and Bed", at 30 copper (3 silver, the pack price in `rules/economy.md`), with quantity 999.
- The room is served stock, like ale and stew. `/accept` pays the price and books the room as served. Nothing goes into the inventory.
- The name holds "Room" and "Bed", so a price question that names a room or a bed opens the room offer through the existing `PriceQuestion` path. No code changes.

## Why

- A room was not a ware, so "How much is a room for the night?" gave the food-and-drink list and opened no offer. Then a yes or no was read as `/say`.
- A stock item uses the offer, `/accept` and `/decline` rules that already work for ale.

## Alternatives rejected

- Teach `PriceQuestion` the words "room" and "bed": this adds a special case for one seller, and the offer still needs a stock item and a price.
