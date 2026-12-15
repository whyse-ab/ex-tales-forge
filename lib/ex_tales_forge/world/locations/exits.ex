defmodule TalesForge.World.Locations.Exits do
  @moduledoc """
  Leaving a room with a grid (docs/design-locations.md, step 2). Pure.

  `/go out` and `/go outside` (#947) leave through the door: the way out
  comes from the place tree (`TalesForge.Game.Rules.Movement.way_out/2`: the
  place's `door`, its only exit, or its parent), so the system decides where
  the character goes and the GM narrates it.
  """

  alias TalesForge.Game.Rules.Movement

  @out ~r/\b(?:out|outside|flee|flees|fleeing|escape|escapes|leave|leaves|leaving|exit|exits|through (?:the |a )?(?:\w+ )?door)\b/iu

  @doc """
  The place a move that names no place leaves for, or nil when the words
  ask for no way out.

      iex> world = %{"locations" => %{"inn" => %{"exits" => ["square"]}, "square" => %{"exits" => ["inn"]}}}
      iex> TalesForge.World.Locations.Exits.way_out(world, "inn", "I flee out the door into the street.")
      "square"
      iex> TalesForge.World.Locations.Exits.way_out(world, "inn", "I walk over to the hearth")
      nil
  """
  @spec way_out(map(), String.t() | nil, String.t()) :: String.t() | nil
  def way_out(world, from, words) do
    if Regex.match?(@out, words), do: through_door(world, from)
  end

  # The place's `door` when it names one, else its first hand-written exit
  # (the street, not the village it is in), else the place tree's way out.
  defp through_door(world, from) do
    place = Map.get(Movement.places(world), from, %{})

    if place["door"],
      do: Movement.way_out(world, from),
      else: List.first(List.wrap(place["exits"])) || Movement.way_out(world, from)
  end
end

defmodule TalesForge.World.Locations.NoMove do
  @moduledoc """
  A move the intent step refuses (Fredrik's rule, 2026-10-21): a character
  travels only to a place the world has and that has a route from where it
  is, and walks only to a spot in its room. A refused move becomes `:other`
  with `parameters["no_move"]`, so nothing happens and the turn costs no
  game time (the action handler, TalesForge.Game.Rules.Actions); the GM gets the note
  (`TalesForge.Game.NoPlace`, `TalesForge.Game.Walk`). Pure.
  """

  alias TalesForge.Game.Rules.Movement
  alias TalesForge.World.Locations.Target

  @doc """
  The walk's parameters, with `"no_move"` when `words` name no spot of the
  room (`context["spot_names"]`, `TalesForge.World.Locations.Spots`).

      iex> TalesForge.World.Locations.NoMove.spot(%{}, %{"spot_names" => %{"hearth" => "open hearth"}}, "the dragon")
      %{"no_move" => true}
      iex> TalesForge.World.Locations.NoMove.spot(%{}, %{"spot_names" => %{"hearth" => "open hearth"}}, "the hearth")
      %{}
  """
  @spec spot(map(), map(), String.t() | nil) :: map()
  def spot(params, context, words) do
    case Target.among(context["spot_names"] || %{}, words || "") do
      {:ok, _item} -> params
      :unknown -> Map.put(params, "no_move", true)
    end
  end
end
