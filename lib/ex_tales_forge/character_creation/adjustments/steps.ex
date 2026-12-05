defmodule TalesForge.CharacterCreation.Adjustments.Steps do
  @moduledoc """
  The net tweaks of `TalesForge.CharacterCreation.Adjustments` applied one
  step at a time, with the rule stated there: a stat point is raised or
  lowered while the base and the final stat (after the race modifiers) stay in
  the point-buy range and a raise has a point left of the budget; a nudge only
  inside the OCEAN range. A step that does not hold is parked with its reason;
  the rest go on.
  """

  alias TalesForge.CharacterCreation.Adjustments
  alias TalesForge.CharacterCreation.Adjustments.Net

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
    do: blocked(tweak, {base, final(base, modifiers)}, range, budget)

  defp final(base, modifiers),
    do: Map.new(base, fn {stat, v} -> {stat, v + Map.get(modifiers, stat, 0)} end)

  # The first range the step would leave: the base before the race, then the
  # final stat; a raise also needs a point left.
  defp blocked({:lower, stat}, {base, final}, {lo, hi}, _budget),
    do: leaves([{:base_low, base[stat] - 1}, {:final_low, final[stat] - 1}], {lo, hi})

  defp blocked({:raise, stat}, {base, final}, {lo, hi}, budget) do
    leaves([{:base_high, base[stat] + 1}, {:final_high, final[stat] + 1}], {lo, hi}) ||
      if budget - (base |> Map.values() |> Enum.sum()) < 1, do: :budget
  end

  defp leaves(checks, {lo, hi}),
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
