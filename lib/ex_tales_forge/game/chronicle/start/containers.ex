defmodule TalesForge.Game.Chronicle.Start.Containers do
  @moduledoc """
  The containers of the starting chronicle (#990).

  A seller's stock goes in the seller's stock container: the container its
  definition names in `"stock_in"`, or one open container at its place
  (`"<seller>_stock"`). The containers that a place authors are in
  `TalesForge.Game.Chronicle.Start.Rooms` (#997).
  """

  @doc "The `thing` and `at` facts of a container `id` named `name` at `place`."
  @spec container(String.t(), String.t(), String.t() | nil) :: [map()]
  def container(id, name, place) do
    [
      %{"fact" => "thing", "id" => id, "name" => name, "kind" => "container"},
      %{"fact" => "at", "thing" => id, "place" => place}
    ]
  end

  @doc """
  The stock container facts of the character, and the holder of its goods.
  A seller's goods go in its stock container: the container its definition
  names in `"stock_in"`, or one open container at its place. Other goods stay
  with the character. `booked` holds the starting facts booked already.
  """
  @spec stock(map(), [map()]) :: {[map()], String.t() | nil}
  def stock(%{definition: %{"stock" => stock}} = character, booked) when is_list(stock) do
    holder = character.definition["stock_in"] || "#{character.id}_stock"
    known = container_ids(booked)
    new = if holder in known, do: [], else: container(holder, "stock", character.location_id)
    {new ++ [%{"fact" => "stock_in", "seller" => character.id, "container" => holder}], holder}
  end

  def stock(character, _booked), do: {[], character.id}

  # The ids of the containers already booked in `booked`: facts or chronicle rows.
  defp container_ids(booked) do
    facts = for(f <- booked, do: Map.get(f, :payload, f))
    for(%{"fact" => "thing", "kind" => "container", "id" => id} <- facts, do: id)
  end

  @doc "The `thing` fact with `appearance`, or the fact as it is when `appearance` is nil."
  @spec put_appearance(map(), String.t() | nil) :: map()
  def put_appearance(thing, nil), do: thing
  def put_appearance(thing, appearance), do: Map.put(thing, "appearance", appearance)
end
