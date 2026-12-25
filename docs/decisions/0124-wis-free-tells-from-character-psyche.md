# WIS matters: free social and place tells from character psyche

- **Date:** 2026-12-25, Bobby, issue 1175
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1175)

## Decision

Give Wisdom (WIS) free perception tells, read in Elixir from the psyche and mind state of the characters in the current place, without hard blocks or extra LLM calls:

- **Three WIS bands (`TalesForge.Characters.Wisdom`):** low (`<= 8`), average (`9..13`), and high (`>= 14`), the same bands as CHA (decision 0123).
- **Tell tiers:** low WIS gets no free tell and sees surface behavior only. Average WIS gets strong, unmistakable tells only: open hostility, visible panic, or obvious agitation. High WIS also gets subtle tells: a polite manner that masks low trust or a guarded purpose, hesitation around a sensitive topic, or a character that seems about to walk out.
- **Sources:** the stored mood, trust toward the player and last mind strategy of each present character, with the current turn's `MindStep` mood, trust and strategy for the addressed character.
- **Dynamic per-turn prompt:** the tells form one `## What you notice` section in the dynamic per-turn prompt of `CharacterVoice` talk turns and of `Game.Context` GM turns. The fixed prompt prefix stays unchanged, so prompt caching holds. The text is plain English, with no internal keys, numbers or labels.

## Why

- WIS had no effect outside skill-check rolls, making it a free dump stat.
- Tales Forge already tracks mood, trust and strategy, so reading them in Elixir gives a payoff with no new state and no extra LLM calls.
- Everyday talk runs through `CharacterVoice`, so tells must fire there as well as on GM enter and look turns.
- Low-WIS players still talk, look and investigate normally; they only miss the free reads.

## Alternatives rejected

- An extra LLM call that invents tells: it costs time and money and can contradict the stored state.
- Hard gates for low-WIS players: the issue keeps tells free and never blocks play.

## Link to issue/PR

- Issue 1175
