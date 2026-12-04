defmodule TalesForge.CharacterCreation.Adjustments do
  @moduledoc """
  The player's own tweaks on the creation page, applied by
  `TalesForge.CharacterCreation.Derive` after the GM's leanings, as pure
  functions over an ordered list.

  * `{:swap, from, to}` moves one point from stat `from` to stat `to` (`"STR"`
    … `"CHA"`). It moves the point-buy base, so the points spent and the stat
    total stay the same. It holds only while both final stats (after the race)
    stay in the point-buy range.
  * `{:nudge, trait, :up | :down}` moves one OCEAN trait one step. It holds only
    while the trait stays in the range of the derived OCEAN.

  The list is applied in order. A tweak that no longer holds (a later accept
  changed the leanings, the people or the class) is dropped, and the rest go
  on; the caller learns which ones were dropped.
  """

  @stats ~w(STR DEX CON INT WIS CHA)
  @traits ~w(openness conscientiousness extraversion agreeableness neuroticism)

  @type t ::
          {:swap, String.t(), String.t()}
          | {:nudge, String.t(), :up | :down}

  @doc "True for a well-formed tweak (known stats or trait, a real move)."
  @spec valid?(term()) :: boolean()
  def valid?({:swap, from, to}), do: from in @stats and to in @stats and from != to
  def valid?({:nudge, trait, dir}), do: trait in @traits and dir in [:up, :down]
  def valid?(_other), do: false

  @doc """
  The base stats after the swaps in `adjustments`, and the swaps that were
  dropped. `modifiers` are the race modifiers; `{lo, hi}` the range of a final
  stat. Nudges pass through.
  """
  @spec swaps(map(), {map(), {integer(), integer()}}, [t()]) :: {map(), [t()]}
  def swaps(base, limits, adjustments),
    do: step(adjustments, base, &swap(&1, &2, limits))

  defp swap({:swap, from, to}, stats, {modifiers, {lo, hi}}) do
    final = &(Map.get(stats, &1, 0) + Map.get(modifiers, &1, 0))

    if final.(from) - 1 >= lo and final.(to) + 1 <= hi,
      do: {:ok, stats |> Map.update!(from, &(&1 - 1)) |> Map.update!(to, &(&1 + 1))},
      else: :drop
  end

  defp swap(_nudge, stats, _limits), do: {:ok, stats}

  @doc "The OCEAN after the nudges in `adjustments`, within `{lo, hi}`, and the nudges that were dropped."
  @spec nudges(map(), {integer(), integer()}, [t()]) :: {map(), [t()]}
  def nudges(ocean, range, adjustments),
    do: step(adjustments, ocean, &nudge(&1, &2, range))

  defp nudge({:nudge, trait, dir}, traits, {lo, hi}) do
    value = Map.fetch!(traits, trait) + if(dir == :up, do: 1, else: -1)
    if value in lo..hi, do: {:ok, Map.put(traits, trait, value)}, else: :drop
  end

  defp nudge(_swap, traits, _range), do: {:ok, traits}

  defp step(adjustments, start, apply) do
    {result, dropped} =
      adjustments
      |> Enum.filter(&valid?/1)
      |> Enum.reduce({start, []}, fn adjustment, {acc, dropped} ->
        case apply.(adjustment, acc) do
          {:ok, next} -> {next, dropped}
          :drop -> {acc, [adjustment | dropped]}
        end
      end)

    {result, Enum.reverse(dropped)}
  end

  @doc "`adjustments` without the `dropped` ones (each dropped one removes one match, in order)."
  @spec without([t()], [t()]) :: [t()]
  def without(adjustments, dropped) do
    adjustments |> Enum.filter(&valid?/1) |> Kernel.--(dropped)
  end
end
