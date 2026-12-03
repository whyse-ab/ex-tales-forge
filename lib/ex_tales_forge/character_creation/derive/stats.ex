defmodule TalesForge.CharacterCreation.Derive.Stats do
  @moduledoc """
  The stats of `TalesForge.CharacterCreation.Derive`, as pure functions of the
  creation rules (`TalesForge.CharacterCreation.rules/1`): the point-buy base
  with the class's and the GM's leanings (`Derive.Leaned`), the race picks and
  modifiers, the player's swaps (`TalesForge.CharacterCreation.Adjustments`)
  and the final stats.
  """

  alias TalesForge.CharacterCreation.{Adjustments, Draft, Options}
  alias TalesForge.CharacterCreation.Derive.Leaned

  @stats ~w(STR DEX CON INT WIS CHA)

  # The suggested base plus the class's leanings, then the GM's leanings, within
  # the range and the budget (`Derive.Leaned`).
  @doc "The point-buy base for `class` with the GM's `leanings`."
  def base(rules, class, leanings) do
    %{"suggested_base" => base, "point_buy" => %{"budget" => budget, "min" => lo, "max" => hi}} =
      rules["creation"]

    class_leanings = rules["labels"]["classes"][class]["stats"]
    canon = Map.new(@stats, &{&1, base + Map.get(class_leanings, &1, 0)})
    Leaned.base(canon, leanings, {budget, lo, hi})
  end

  # A race with a stat choice puts it on the highest base stats (stat order breaks ties).
  @doc "The stats a race with a choice puts its bonus on: the highest of `base`."
  def race_picks(rules, race, base) do
    case Options.race_choice(rules["creation"], race) do
      nil ->
        []

      %{"count" => count, "from" => from} ->
        from
        |> Enum.sort_by(&{-Map.get(base, &1, 0), index(&1)})
        |> Enum.take(count)
        |> Enum.sort_by(&index/1)
    end
  end

  @doc "The race modifiers of `draft`, with its race picks."
  def modifiers(rules, %Draft{race: race, race_picks: picks}) do
    fixed = rules["labels"]["races"][race]["stats"]

    case Options.race_choice(rules["creation"], race) do
      nil ->
        fixed

      %{"amount" => amount, "replaces" => replaces} ->
        without = Map.merge(fixed, replaces, fn _stat, value, replaced -> value - replaced end)

        Enum.reduce(picks, without, fn stat, acc ->
          Map.update(acc, stat, amount, &(&1 + amount))
        end)
    end
  end

  @doc "The final stats of `draft`: the base plus the race modifiers."
  def final(rules, %Draft{base_stats: base} = draft) do
    modifiers = modifiers(rules, draft)
    Map.new(@stats, &{&1, Map.get(base, &1, 0) + Map.get(modifiers, &1, 0)})
  end

  @doc """
  `draft` with the player's swaps on its base (each one only while both final
  stats stay in the point-buy range), and the swaps that were dropped.
  """
  @spec swapped(map(), Draft.t(), [Adjustments.t()]) :: {Draft.t(), [Adjustments.t()]}
  def swapped(rules, %Draft{} = draft, adjustments) do
    %{"min" => lo, "max" => hi} = rules["creation"]["point_buy"]

    {base, dropped} =
      Adjustments.swaps(draft.base_stats, {modifiers(rules, draft), {lo, hi}}, adjustments)

    {%{draft | base_stats: base}, dropped}
  end

  defp index(stat), do: Enum.find_index(@stats, &(&1 == stat))
end
