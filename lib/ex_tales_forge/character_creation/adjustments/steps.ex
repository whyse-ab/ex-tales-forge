defmodule TalesForge.CharacterCreation.Adjustments.Steps do
  @moduledoc """
  The net tweaks of `TalesForge.CharacterCreation.Adjustments` applied one
  step at a time, with the rule stated there: a stat point moves only while
  both stats stay in the point-buy range before and after the race
  modifiers, a nudge only inside the OCEAN range. A step that does not hold
  is parked with its reason; the rest go on.
  """

  alias TalesForge.CharacterCreation.Adjustments
  alias TalesForge.CharacterCreation.Adjustments.Net

  @doc """
  The base stats after the net swaps, and the parked steps. `modifiers` are
  the race modifiers; `{lo, hi}` the point-buy range, for the base and the
  final stat alike.
  """
  @spec swaps(map(), {map(), {integer(), integer()}}, Adjustments.t() | [Adjustments.tweak()]) ::
          {map(), [Adjustments.parked()]}
  def swaps(base, limits, net),
    do: walk(swap_steps(Net.new(net)), base, &swap(&1, &2, limits))

  @doc "The OCEAN after the net nudges, within `{lo, hi}`, and the parked steps."
  @spec nudges(map(), {integer(), integer()}, Adjustments.t() | [Adjustments.tweak()]) ::
          {map(), [Adjustments.parked()]}
  def nudges(ocean, range, net),
    do: walk(nudge_steps(Net.new(net)), ocean, &nudge(&1, &2, range))

  # The stat deltas as one-point swaps: each giver (in sheet order) to each taker.
  defp swap_steps(%{stats: stats}) do
    units = fn sign ->
      for s <- Net.stats(), n = sign * Map.get(stats, s, 0), _ <- 1..n//1, do: s
    end

    Enum.zip_with(units.(-1), units.(1), &{:swap, &1, &2})
  end

  defp nudge_steps(%{ocean: ocean}) do
    for t <- Net.traits(),
        n = Map.get(ocean, t, 0),
        _ <- 1..abs(n)//1,
        do: {:nudge, t, if(n > 0, do: :up, else: :down)}
  end

  defp swap({:swap, from, to} = tweak, base, {modifiers, range}) do
    case blocked(tweak, {base, final(base, modifiers)}, range) do
      nil -> {:ok, base |> Map.update!(from, &(&1 - 1)) |> Map.update!(to, &(&1 + 1))}
      why -> {:park, why}
    end
  end

  defp final(base, modifiers),
    do: Map.new(base, fn {stat, v} -> {stat, v + Map.get(modifiers, stat, 0)} end)

  # The first range the swap would leave: the base before the race, then the final stat.
  defp blocked({:swap, from, to}, {base, final}, {lo, hi}) do
    [
      {:base_low, base[from] - 1},
      {:base_high, base[to] + 1},
      {:final_low, final[from] - 1},
      {:final_high, final[to] + 1}
    ]
    |> Enum.find_value(fn {why, value} -> if value not in lo..hi, do: why end)
  end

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
