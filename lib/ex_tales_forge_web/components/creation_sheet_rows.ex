defmodule TalesForgeWeb.CreationSheetRows do
  @moduledoc """
  What `TalesForgeWeb.CreationSheetStats` shows, worked out from the live
  sheet, the budget (`TalesForge.Characters.Creation.Derive.Budget`) and the
  parked steps: a row per stat (final number, the lean and wording of the
  poles, what its − and + may do) and a line per parked step with its reason.
  """

  alias TalesForgeWeb.CreationSheet

  # code, name, low pole, high pole
  @stats [
    {"STR", "Strength", "slight", "mighty"},
    {"DEX", "Dexterity", "clumsy", "nimble"},
    {"CON", "Constitution", "delicate", "hardy"},
    {"INT", "Intelligence", "simple", "brilliant"},
    {"WIS", "Wisdom", "rash", "wise"},
    {"CHA", "Charisma", "awkward", "charming"}
  ]

  @doc """
  A row per stat. `ctx` is `%{sheet: map | nil, budget: map | nil, range: {lo, hi}}`.
  A stat reads "—" (`value: nil`) before the core is set.
  """
  @spec rows(map()) :: [map()]
  def rows(ctx), do: Enum.map(@stats, &row(&1, ctx))

  defp row({stat, name, low, high}, %{sheet: sheet} = ctx) do
    value = if sheet, do: sheet["stats"][stat]
    lean = lean(value)

    %{
      stat: stat,
      name: name,
      low: low,
      high: high,
      value: value,
      lean: lean,
      words: words(lean, low, high),
      up: up({stat, value}, ctx),
      down: down({stat, value}, ctx)
    }
  end

  # A stat leans low at 3 to 8, high at 13 to 18 and is even between, around the suggested 12.
  defp lean(nil), do: nil
  defp lean(value) when value <= 8, do: "low"
  defp lean(value) when value >= 13, do: "high"
  defp lean(_value), do: "even"

  defp words("low", low, _high), do: "rather #{low}"
  defp words("high", _low, high), do: "rather #{high}"
  defp words(_even, low, high), do: "between #{low} and #{high}"

  # What stops a + or a −: the end of the range or of the base, or, for a +, no point left.
  defp up({_stat, nil}, _ctx), do: nil
  defp up({_stat, value}, %{range: {_lo, hi}}) when value >= hi, do: :end

  defp up({stat, _value}, %{budget: %{raise: raise}}) do
    case raise[stat] do
      nil -> nil
      :budget -> :budget
      _range -> :end
    end
  end

  defp up(_stat, _ctx), do: nil

  defp down({_stat, nil}, _ctx), do: nil
  defp down({_stat, value}, %{range: {lo, _hi}}) when value <= lo, do: :end
  defp down({stat, _value}, %{budget: %{lower: lower}}), do: lower[stat] && :end
  defp down(_stat, _ctx), do: nil

  @doc "The points left to show, or `nil` before the core is set."
  @spec left(map() | nil, map() | nil) :: integer() | nil
  def left(%{} = _sheet, %{left: left}), do: left
  def left(_sheet, _budget), do: nil

  @doc "A number with a real minus sign for a negative one: `−3`."
  @spec signed(integer()) :: String.t()
  def signed(n) when n < 0, do: "−#{abs(n)}"
  def signed(n), do: to_string(n)

  @doc """
  The parked steps as lines, the same step once with its count: `%{id, text, values}`,
  where `values` are the `phx-value-*` of its Discard button.
  """
  @spec parked([{term(), atom()}], {integer(), integer()}) :: [map()]
  def parked(parked, range) do
    parked
    |> Enum.frequencies()
    |> Enum.sort()
    |> Enum.with_index(fn {{tweak, reason}, n}, i ->
      %{
        id: "sheet-parked-#{i}",
        text: "Your #{move(tweak)}#{times(n)}: #{why(tweak, reason, range)}.",
        values: discard_values(tweak)
      }
    end)
  end

  defp why({:raise, _stat}, :budget, _range), do: "no points left"

  defp why({:raise, stat}, :base_high, {_lo, hi}),
    do: "#{stat} would go above #{hi} before the people's bonus"

  defp why({:raise, stat}, :final_high, {_lo, hi}), do: "#{stat} would go above #{hi}"

  defp why({:lower, stat}, :base_low, {lo, _hi}),
    do: "#{stat} would go below #{lo} before the people's bonus"

  defp why({:lower, stat}, :final_low, {lo, _hi}), do: "#{stat} would go below #{lo}"
  defp why(_nudge, _reason, _range), do: "the scale ends there"

  defp times(1), do: ""
  defp times(n), do: " (×#{n})"

  defp discard_values({kind, stat}) when kind in [:raise, :lower],
    do: %{"phx-value-kind" => to_string(kind), "phx-value-a" => stat}

  defp discard_values({:nudge, trait, dir}),
    do: %{"phx-value-kind" => "nudge", "phx-value-a" => trait, "phx-value-b" => to_string(dir)}

  defp move({:raise, stat}), do: "raise of #{stat}"
  defp move({:lower, stat}), do: "lower of #{stat}"

  defp move({:nudge, trait, dir}) do
    {low, high} = CreationSheet.poles(trait)
    "nudge toward #{if dir == :up, do: high, else: low}"
  end
end
