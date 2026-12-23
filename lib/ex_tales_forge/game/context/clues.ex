defmodule TalesForge.Game.Context.Clues do
  @moduledoc """
  The items that the player character picks up or inspects in a turn, with
  the appearance that the item catalogue gives (#1188). The per-turn GM
  prompt shows each appearance and asks the GM to apply the INT reasoning
  cue of the fixed prompt prefix (`TalesForge.Game.Context.Reasoning`).
  Pure.

      iex> TalesForge.Game.Context.Clues.section(%{clues: []})
      nil
  """

  alias TalesForge.Game.Chronicle.Facts

  @doc """
  The items of the turn `turn` (a turn state): the items that the facts of
  the turn move to a player character, then the item that the player action
  inspects (`:observe`). Each is a map with `"name"` and `"appearance"`, once each.
  """
  @spec of_turn(map()) :: [map()]
  def of_turn(%{chronicle: chronicle, facts: new, intent: intent}),
    do: items(chronicle ++ new, picked(chronicle ++ new, new) ++ [target(intent)])

  @doc "The items of the ids `ids` on the chronicle `rows`, once each. Other ids are dropped."
  @spec items([Facts.row()], [term()]) :: [map()]
  def items(rows, ids) do
    things = Map.new(Facts.things(rows))

    for id <- Enum.uniq(ids),
        %{"kind" => "item"} = item <- [Map.get(things, id)],
        do: %{"name" => item["name"] || id, "appearance" => item["appearance"]}
  end

  # The items that the new rows `new` move to a player character.
  defp picked(rows, new) do
    players = for %{"who" => who} <- Facts.facts(rows, "player"), do: who

    for %{"thing" => t, "place" => p} = at <- Facts.facts(new, "at"),
        p in players and Map.get(at, "quantity", 1) > 0,
        do: t
  end

  # Only an inspect action (`:observe`) makes its target a clue. Drop, give,
  # sell and other item actions do not.
  defp target(%{action: %{action_type: :observe, target: target}}), do: target
  defp target(_intent), do: nil

  @doc "The items of a GM context as a per-turn prompt section, or nil with none."
  @spec section(map()) :: String.t() | nil
  def section(%{clues: [_ | _] = clues}) do
    lines = Enum.map_join(clues, "\n", &line/1)

    "## Items the character picks up or inspects now\n" <>
      lines <>
      "\nApply the character's INT reasoning cue (see Reasoning (INT)) to these items. " <>
      "Narrate each item as its appearance says."
  end

  def section(_context), do: nil

  defp line(%{"name" => name, "appearance" => a}) when is_binary(a), do: "- #{name}: #{a}"
  defp line(%{"name" => name}), do: "- #{name}"
end
