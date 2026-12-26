# Physical-world Chronicle primitives and resolution gates

- **Date:** 2026-12-26, Fredrik and Case, issue 1287
- **Status:** agreed (2026-12-26)

## Decision

Model physical-world Chronicle changes on two axes: three primitives (what facts change) crossed with three resolution gates (how an attempted primitive commits).

### Design rule

When a family of domain verbs shares the same underlying state transition, dig a layer deeper and unify execution onto one primitive while keeping verb-specific policy and resolution separate.

### Axis 1: Three physical-world primitives (what facts change)

1. **`Move(character, from_place, to_place, route)`**
   - Single execution primitive for `go`, `enter`, `leave`, and character-initiated movement.
   - Verbs differ only in how `to_place` is resolved: a named target place, an enclosing place, or an outward route.
   - Invariant: every character is in exactly one valid place at any moment.
   - Leaving a conversation without moving to another place does not call `Move`.
2. **`Exchange(holder_a, out_a, holder_b, out_b)`**
   - Single atomic zero-sum transfer of items and coins between any two holders (a character or a place) for `buy`, `sell`, `barter`, `give`, `drop`, and `take`.
   - `Exchange` enforces conservation structurally: both holders must hold their outgoing items and coins (in character inventory or at the place) and be in the same place.
3. **`Transform` (future)**
   - Explicit consume-and-produce or state-change rule for crafting, cooking, smelting, consumables (`ore + heat -> metal`, `seed + water + earth + heat -> plant`), and vitality changes (damage and healing).
   - Preserves double-entry accounting so items and coins are never minted silently.

### Axis 2: Three resolution gates (how an attempted primitive commits)

1. **`direct`**
   - Physically feasible, so it commits immediately (`drop`, `go` down an open route, unowned `take`).
2. **`consensual`**
   - Starts `:proposed` (one side has consented, nothing has moved yet) and waits on the other holder (`buy`, `sell`, `barter`, `give`).
   - An offer is not a separate primitive. It is a `:proposed` `Exchange` that settles when the other holder agrees (with no Persuasion roll needed to accept stated terms), gets replaced by a counter-proposal, or cancels on decline or `Move`.
   - Offer validity reduces to `Exchange.feasible?`.
3. **`contested`**
   - Attempted against resistance and resolved by a check or opposition (`attack` as a contested vitality `Transform`, `pickpocket` or theft as a contested `Exchange`, forcing a locked route as a contested `Move`).

### Coercion and robbery

Model coercion ("your gold or your life") as a one-sided `:proposed` `Exchange` paired with a threatened contested consequence (`Attack` on refusal). Keep the threat outside `Exchange`'s conserved bundle of items and coins. The target character's psyche decides whether to comply, refuse, or flee (`Move`).

### Follow-up sequence

1. Add `StreamData` conservation property tests first (`#1286`).
2. Unify `buy`, `sell`, `give`, `take`, and `drop` execution onto `Exchange`.

## Why

- Separate per-verb handlers duplicate feasibility checks, Chronicle writes, and conservation rules, which lets items or coins drift or duplicate across verbs.
- Treating an offer as a `:proposed` `Exchange` removes a parallel offer state machine and ties offer validity directly to `Exchange.feasible?`.
- Crossing three primitives with three resolution gates covers movement, trade, offers, coercion, crafting, and combat with one small mental model.

## Alternatives rejected

- Keep separate execution handlers for `buy`, `sell`, `barter`, `give`, `drop`, and `take`.
- Model offers as a separate domain primitive outside `Exchange`.
- Put threats or coercion inside `Exchange`'s conserved bundle instead of pairing a `:proposed` `Exchange` with a threatened contested consequence.

## Link to issue/PR

- Issue #1287
