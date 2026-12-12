defmodule TalesForge.Characters.Creation.Adjustments do
  @moduledoc """
  The player's own tweaks on the creation page, kept as net numbers and
  applied by `TalesForge.Characters.Creation.Derive` after the GM's leanings.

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

  alias TalesForge.Characters.Creation.Adjustments.{Net, Steps}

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

defmodule TalesForge.Characters.Creation.Adjustments.Net do
  @moduledoc """
  The net store of `TalesForge.Characters.Creation.Adjustments`: a delta per
  stat and an offset per trait, with no zero entries, so taps that cancel
  leave nothing and the store has at most six plus five entries. The stat
  deltas need not sum to zero: a raise spends a leftover point of the
  budget, a lower frees one.

  A draft saved before the sliders may hold `{:swap, from, to}` taps (a list
  from before slice 6) or a net whose stat deltas sum to zero (slice 6).
  `new/1` still reads both, a swap as a lower of `from` and a raise of `to`.
  The page no longer makes a swap.
  """

  alias TalesForge.Characters.Creation.Adjustments

  defstruct stats: %{}, ocean: %{}

  @typedoc "The net tweaks: a delta per stat and an offset per trait, no zero entries."
  @type t :: %__MODULE__{stats: %{String.t() => integer()}, ocean: %{String.t() => integer()}}

  @stats ~w(STR DEX CON INT WIS CHA)
  @traits ~w(openness conscientiousness extraversion agreeableness neuroticism)

  @doc "The six stats, in sheet order."
  @spec stats() :: [String.t()]
  def stats, do: @stats

  @doc "The five OCEAN traits, in sheet order."
  @spec traits() :: [String.t()]
  def traits, do: @traits

  @doc "True for a well-formed tap (a known stat or trait, a real move)."
  @spec valid?(term()) :: boolean()
  def valid?({kind, stat}) when kind in [:raise, :lower], do: stat in @stats
  def valid?({:nudge, trait, dir}), do: trait in @traits and dir in [:up, :down]
  def valid?(_other), do: false

  @doc "No tweaks."
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc """
  The net tweaks in `term`: already net (the struct, or the plain map a draft
  saved in slice 6 holds), or the ordered list a draft saved before that
  (each entry folded in, an old swap as a lower and a raise). Anything else is
  no tweaks.
  """
  @spec new(term()) :: t()
  def new(%{stats: %{}, ocean: %{}} = net),
    do: struct(__MODULE__, Map.take(net, [:stats, :ocean]))

  def new(list) when is_list(list), do: Enum.reduce(list, new(), &fold(&2, &1))
  def new(_other), do: new()

  @doc "`net` with the tap folded in; a malformed tap (or an old swap) changes nothing."
  @spec add(t(), term()) :: t()
  def add(net, tweak) do
    net = new(net)

    case valid?(tweak) and tweak do
      {:raise, stat} -> %{net | stats: bump(net.stats, stat, 1)}
      {:lower, stat} -> %{net | stats: bump(net.stats, stat, -1)}
      {:nudge, trait, :up} -> %{net | ocean: bump(net.ocean, trait, 1)}
      {:nudge, trait, :down} -> %{net | ocean: bump(net.ocean, trait, -1)}
      false -> net
    end
  end

  # Reading only: a pre-slice-6 list may hold swaps.
  defp fold(net, {:swap, from, to}) when from in @stats and to in @stats and from != to,
    do: net |> add({:lower, from}) |> add({:raise, to})

  defp fold(net, tweak), do: add(net, tweak)

  @doc "`net` without one `tweak`: the tap that takes it back."
  @spec undo(t(), Adjustments.tweak()) :: t()
  def undo(net, {:raise, stat}), do: add(net, {:lower, stat})
  def undo(net, {:lower, stat}), do: add(net, {:raise, stat})
  def undo(net, {:nudge, trait, :up}), do: add(net, {:nudge, trait, :down})
  def undo(net, {:nudge, trait, :down}), do: add(net, {:nudge, trait, :up})
  def undo(net, _other), do: new(net)

  @doc "How many entries `net` has."
  @spec size(t()) :: non_neg_integer()
  def size(%{stats: stats, ocean: ocean}), do: map_size(stats) + map_size(ocean)

  defp bump(map, key, by) do
    case Map.get(map, key, 0) + by do
      0 -> Map.delete(map, key)
      n -> Map.put(map, key, n)
    end
  end
end

defmodule TalesForge.Characters.Creation.Adjustments.Steps do
  @moduledoc """
  The net tweaks of `TalesForge.Characters.Creation.Adjustments` applied one
  step at a time, with the rule stated there: a stat point is raised or
  lowered while the base and the final stat (after the race modifiers) stay in
  the point-buy range and a raise has a point left of the budget; a nudge only
  inside the OCEAN range. A step that does not hold is parked with its reason;
  the rest go on.
  """

  alias TalesForge.Characters.Creation.Adjustments
  alias TalesForge.Characters.Creation.Adjustments.Net

  @typedoc "The race modifiers, the point-buy range `{lo, hi}` of a base and a final stat, and the budget."
  @type limits :: {map(), {integer(), integer()}, integer()}

  @doc """
  The base stats after the net raises and lowers, and the parked steps. All
  lowers go first (each frees a point), then the raises, so a net that moved a
  point from one stat to another still holds at a full budget.
  """
  @spec stats(map(), limits(), Adjustments.t() | [Adjustments.tweak()]) ::
          {map(), [Adjustments.parked()]}
  def stats(base, limits, net),
    do: walk(stat_steps(Net.new(net)), base, &stat(&1, &2, limits))

  @doc "The OCEAN after the net nudges, within `{lo, hi}`, and the parked steps."
  @spec nudges(map(), {integer(), integer()}, Adjustments.t() | [Adjustments.tweak()]) ::
          {map(), [Adjustments.parked()]}
  def nudges(ocean, range, net),
    do: walk(nudge_steps(Net.new(net)), ocean, &nudge(&1, &2, range))

  # The stat deltas as one-point steps: every lower (sheet order), then every raise.
  defp stat_steps(%{stats: stats}) do
    units = fn sign, tag ->
      for s <- Net.stats(), n = sign * Map.get(stats, s, 0), _ <- 1..n//1, do: {tag, s}
    end

    units.(-1, :lower) ++ units.(1, :raise)
  end

  defp nudge_steps(%{ocean: ocean}) do
    for t <- Net.traits(),
        n = Map.get(ocean, t, 0),
        _ <- 1..abs(n)//1,
        do: {:nudge, t, if(n > 0, do: :up, else: :down)}
  end

  defp stat({kind, stat} = tweak, base, limits) do
    case blocked(tweak, base, limits) do
      nil -> {:ok, Map.update!(base, stat, &(&1 + if(kind == :raise, do: 1, else: -1)))}
      why -> {:park, why}
    end
  end

  @doc "Why one raise or lower of `base` does not hold now, or `nil` when it does."
  @spec blocked({:raise | :lower, String.t()}, map(), limits()) ::
          Adjustments.reason() | nil
  def blocked(tweak, base, {modifiers, range, budget}),
    do: blocked(tweak, %{base: base, final: final(base, modifiers), range: range, budget: budget})

  defp final(base, modifiers),
    do: Map.new(base, fn {stat, v} -> {stat, v + Map.get(modifiers, stat, 0)} end)

  # The first range the step would leave: the base before the race, then the
  # final stat; a raise also needs a point left.
  defp blocked({:lower, stat}, at),
    do: leaves(at, [{:base_low, at.base[stat] - 1}, {:final_low, at.final[stat] - 1}])

  defp blocked({:raise, stat}, at) do
    leaves(at, [{:base_high, at.base[stat] + 1}, {:final_high, at.final[stat] + 1}]) ||
      if at.budget - (at.base |> Map.values() |> Enum.sum()) < 1, do: :budget
  end

  defp leaves(%{range: {lo, hi}}, checks),
    do: Enum.find_value(checks, fn {why, value} -> if value not in lo..hi, do: why end)

  defp nudge({:nudge, trait, dir}, traits, {lo, hi}) do
    value = Map.fetch!(traits, trait) + if(dir == :up, do: 1, else: -1)
    if value in lo..hi, do: {:ok, Map.put(traits, trait, value)}, else: {:park, :ocean_end}
  end

  defp walk(steps, start, apply) do
    {result, parked} =
      Enum.reduce(steps, {start, []}, fn tweak, {acc, parked} ->
        case apply.(tweak, acc) do
          {:ok, next} -> {next, parked}
          {:park, why} -> {acc, [{tweak, why} | parked]}
        end
      end)

    {result, Enum.reverse(parked)}
  end
end
