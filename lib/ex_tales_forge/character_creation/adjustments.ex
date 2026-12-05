defmodule TalesForge.CharacterCreation.Adjustments do
  @moduledoc """
  The player's own tweaks on the creation page, kept as net numbers and
  applied by `TalesForge.CharacterCreation.Derive` after the GM's leanings.

  A tap is one tweak:

  * `{:raise, stat}` adds one point to a stat's point-buy base (`"STR"` …
    `"CHA"`), spending a point left of the budget; `{:lower, stat}` takes one
    off and frees it.
  * `{:nudge, trait, :up | :down}` moves one OCEAN trait one step.

  The draft keeps only the net result (`t()`, `Adjustments.Net`): a delta per
  stat and an offset per trait, so it has at most six plus five entries,
  and a tap that cancels an earlier one leaves nothing behind. The stat
  deltas need not sum to zero. An older draft may hold swaps: `new/1` reads
  them as a lower and a raise, and nothing makes one now.

  **The rule.** The budget is `budget` points (75) on the base stats. A
  raise holds only while the base and the final stat (the base plus the race
  modifier) stay in the point-buy range (`min`..`max`, 3..18 in
  `priv/characters/creation.json`) and a point is left; a lower only while
  both stay in range. All lowers apply first, then the raises. A nudge holds
  only while the trait stays in the derived OCEAN range.

  A step that does not hold now is **parked**, never deleted: the net
  numbers stay on the draft, every derive tries them again (a later answer
  may make room), and the player may discard one (`undo/2`). `stats/3` and
  `nudges/3` (`Adjustments.Steps`) say which steps are parked and why.
  """

  alias TalesForge.CharacterCreation.Adjustments.{Net, Steps}

  @typedoc "One tap."
  @type tweak ::
          {:raise, String.t()}
          | {:lower, String.t()}
          | {:nudge, String.t(), :up | :down}

  @typedoc "The net tweaks: stat deltas and trait offsets, no zero entries."
  @type t :: Net.t()

  @typedoc "Why a step is parked."
  @type reason :: :base_low | :base_high | :final_low | :final_high | :budget | :ocean_end

  @typedoc "A step that does not hold now, and why."
  @type parked :: {tweak(), reason()}

  @doc "True for a well-formed tap (known stats or trait, a real move)."
  @spec valid?(term()) :: boolean()
  defdelegate valid?(tweak), to: Net

  @doc "No tweaks."
  @spec new() :: t()
  defdelegate new(), to: Net

  @doc "The net tweaks in `term`: already net, or a pre-slice-6 ordered list, folded in (`Net.new/1`)."
  @spec new(term()) :: t()
  defdelegate new(term), to: Net

  @doc "`net` with the tap folded in; a tap that cancels leaves no entry (`Net.add/2`)."
  @spec add(t(), term()) :: t()
  defdelegate add(net, tweak), to: Net

  @doc "`net` without one `tweak`, a parked one the player discards (`Net.undo/2`)."
  @spec undo(t(), tweak()) :: t()
  defdelegate undo(net, tweak), to: Net

  @doc "How many entries `net` has (at most 6 + 5)."
  @spec size(t()) :: non_neg_integer()
  defdelegate size(net), to: Net

  @doc "The base stats after the net raises and lowers, and the parked steps (`Steps.stats/3`)."
  @spec stats(map(), Steps.limits(), t() | [tweak()]) :: {map(), [parked()]}
  defdelegate stats(base, limits, net), to: Steps

  @doc "The OCEAN after the net nudges, and the parked steps (`Steps.nudges/3`)."
  @spec nudges(map(), {integer(), integer()}, t() | [tweak()]) :: {map(), [parked()]}
  defdelegate nudges(ocean, range, net), to: Steps
end
