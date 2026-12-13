defmodule TalesForge.World.Locations.Exits do
  @moduledoc """
  Leaving a room with a grid (docs/design-locations.md, step 2). Pure.

  A move whose target is no place ("I flee out the door into the street",
  "I head out") leaves through the door: the destination comes from the
  place tree (`TalesForge.Turn.Rules.Movement.way_out/2`: the place's `door`, its
  only exit, or its parent), so the system decides where the character goes
  and the GM narrates it. Any other move to no place stays a walk inside the
  room (`TalesForge.World.Locations.Walk`).
  """

  alias TalesForge.Game.Schemas.SingleAction
  alias TalesForge.Turn.Rules.Movement
  alias TalesForge.World.Locations.NoMove

  @out ~r/\b(?:out|outside|flee|flees|fleeing|escape|escapes|leave|leaves|leaving|exit|exits|through (?:the |a )?(?:\w+ )?door)\b/iu

  @doc """
  A move whose target names no place, in a room with a grid: a move to the
  way out when its words (the target and the player's `"overall_intent"`)
  ask for one, else no move, with the target kept in `"walk_to"` for the
  walk inside the room (`TalesForge.Game.Turn.Walk`).
  """
  @spec no_place(SingleAction.t(), map()) :: SingleAction.t()
  def no_place(%SingleAction{} = action, context) do
    world = %{"locations" => context["places"] || %{}, "features" => context["features"]}
    words = "#{action.target} #{context["overall_intent"]}"

    case way_out(world, context["location_id"], words) do
      nil ->
        %SingleAction{
          action
          | action_type: :other,
            target: nil,
            parameters: walk_to(action, context)
        }

      place ->
        %SingleAction{action | target: place}
    end
  end

  defp walk_to(action, context) do
    params = Map.put(action.parameters || %{}, "walk_to", action.target)
    NoMove.spot(params, context, action.target || context["overall_intent"])
  end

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
  game time (the action handler, TalesForge.Game.ActionHandler); the GM gets the note
  (`TalesForge.Game.Turn.NoPlace`, `TalesForge.Game.Turn.Walk`). Pure.
  """

  alias TalesForge.Game.Schemas.SingleAction
  alias TalesForge.Turn.Rules.Movement
  alias TalesForge.World.Locations.Target

  @doc """
  No move to a place: a move that named a target carries it in
  `parameters["no_place"]` (a place's name for a place id).

      iex> alias TalesForge.Game.Schemas.SingleAction
      iex> move = %SingleAction{action_type: :move, target: "castle", parameters: %{}}
      iex> TalesForge.World.Locations.NoMove.place(move, %{}).parameters
      %{"no_move" => true, "no_place" => "castle"}
  """
  @spec place(SingleAction.t(), map()) :: SingleAction.t()
  def place(%SingleAction{target: target} = action, world) when is_binary(target) do
    what = if Map.has_key?(Movement.places(world), target), do: Movement.name(world, target)
    refuse(action, %{"no_place" => what || String.replace(target, "_", " ")})
  end

  def place(action, _world), do: refuse(action, %{})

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

  defp refuse(action, params) do
    params = Map.merge(action.parameters || %{}, Map.put(params, "no_move", true))
    %SingleAction{action | action_type: :other, target: nil, parameters: params}
  end
end
