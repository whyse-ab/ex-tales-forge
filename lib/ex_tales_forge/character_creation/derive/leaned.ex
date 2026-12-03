defmodule TalesForge.CharacterCreation.Derive.Leaned do
  @moduledoc """
  How `TalesForge.CharacterCreation.Derive` turns the GM's
  `TalesForge.CharacterCreation.Leanings` into numbers, as pure functions.

  * **Stats.** The base (the suggested base plus the class's canon leanings)
    moves two points for a `strong` stat and two down for a `weak` one, within
    the point-buy range. When the points are over the budget, the highest stat
    comes down one at a time, an unleaned or weak stat before a strong one.
    The budget is a maximum: points left unspent stay unspent.
  * **OCEAN.** Each trait moves two points for `higher` or `lower`, within the
    range the derived OCEAN uses (`range/0`, 1 to 10; the stored character
    allows 0 to 10).
  """

  alias TalesForge.CharacterCreation.Leanings

  @stats ~w(STR DEX CON INT WIS CHA)
  @step 2
  @ocean_lo 1
  @ocean_hi 10

  @doc "The range of a derived OCEAN trait."
  @spec range() :: {pos_integer(), pos_integer()}
  def range, do: {@ocean_lo, @ocean_hi}

  @doc """
  The point-buy base for `canon` (stat => value, the suggested base plus the
  class's leanings) with `leanings`, in `lo..hi` and within `budget`.
  """
  @spec base(%{String.t() => integer()}, Leanings.t(), {integer(), integer(), integer()}) ::
          %{String.t() => integer()}
  def base(canon, leanings, {budget, lo, hi}) do
    @stats
    |> Map.new(&{&1, clamp(Map.fetch!(canon, &1) + stat_step(leanings, &1), lo, hi)})
    |> fit(leanings, {budget, lo})
  end

  defp stat_step(leanings, stat) do
    case Leanings.stat(leanings, stat) do
      :strong -> @step
      :weak -> -@step
      nil -> 0
    end
  end

  defp fit(stats, leanings, {budget, lo} = limits) do
    if Enum.sum(Map.values(stats)) <= budget do
      stats
    else
      {stat, _value} =
        stats
        |> Enum.filter(fn {_stat, value} -> value > lo end)
        |> Enum.max_by(fn {stat, value} -> {keep(leanings, stat), value, -index(stat)} end)

      stats |> Map.update!(stat, &(&1 - 1)) |> fit(leanings, limits)
    end
  end

  # Lower is cut first: a strong stat is the last to come down.
  defp keep(leanings, stat), do: if(Leanings.stat(leanings, stat) == :strong, do: 0, else: 1)

  @doc "The derived OCEAN with `leanings`, within `range/0`."
  @spec ocean(%{String.t() => integer()}, Leanings.t()) :: %{String.t() => integer()}
  def ocean(ocean, leanings) do
    Map.new(ocean, fn {trait, value} ->
      step =
        case Map.get(leanings, trait) do
          :higher -> @step
          :lower -> -@step
          nil -> 0
        end

      {trait, clamp(value + step, @ocean_lo, @ocean_hi)}
    end)
  end

  defp clamp(value, lo, hi), do: value |> max(lo) |> min(hi)
  defp index(stat), do: Enum.find_index(@stats, &(&1 == stat))
end
