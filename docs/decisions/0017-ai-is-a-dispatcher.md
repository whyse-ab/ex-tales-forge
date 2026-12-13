# AI is a dispatcher: the game owns prompts and meaning

- **Date:** 2026-12-13, agreed by Fredrik
- **Status:** accepted
- **Builds on:** [0012, Code areas](0012-code-areas.md)

## Context

The AI area reaches into the game about 70 times. Jev's reading code (`ai/jev/reading.ex`) looks up inventory, offers, prices, rest, the world clock and the movement tree itself. The GM prompt builder (`ai/prompt/sections.ex`) calls combat, premise checks, scene context and trade. So Turn calls AI and AI calls Turn: a cycle, game rules in two places, and Jev cannot be tested or evaluated with plain data.

## Decision

The AI area knows nothing about the game. It only dispatches a call to the right model.

```elixir
# prose: the game builds the prompt, AI streams free text
Turn.narrate(ctx)           -> AI.llm(prompt)

# structured: the game builds the input and names the struct, AI returns it
Turn.read_intent(ctx, line) -> AI.jev(input, Intent)   # %Intent{}
```

- **The game owns meaning.** Prompt text (GM voice, scene, combat wording), Jev's input and the output structs live on the game side, mostly in Turn. `prompt/`, `gm_reasoning.ex` and Jev's reading logic move out of AI.
- **Context is plain data.** The game builds it before the call. Nothing in AI looks anything up.
- **AI owns the plumbing.** Model choice, supplier adapters, retries, streaming, logging each call and its cost, and checking that Jev's answer fits the requested struct.
- The call-type rule still holds: structured in and out is Elixir, unstructured in and structured out is Jev, prose out is the LLM.

## Rejected

- **AI calls only the public `TalesForge.Turn` module.** Cheaper, but keeps the cycle and the rule knowledge in AI.
- **Leave it.**

## Consequences

- AI shrinks to about 6 files; no `Game.*` or `Turn.*` references in `lib/ex_tales_forge/ai`, which the later CI boundary check can enforce.
- Jev evals can run on plain data.
- The work starts after #885, with trade readings first, checked against the Jev eval scores. Pulling the rules book out of the GM prompt fits the same work.
