defmodule TalesForge.Game.Chronicle.Start.Containers do
  @moduledoc """
  The containers of the starting chronicle (#990).

  The Valley Inn gets its bar counter (Brenna's stock container) and a
  closed chest with a torch. A seller's stock goes in the seller's stock
  container: the container its definition names in `"stock_in"`, or one open
  container at its place (`"<seller>_stock"`).
  """

  alias TalesForge.Characters

  @doc "The facts of the containers of the Valley Inn, when the world has it."
  @spec room([map()]) :: [map()]
  def room(places) do
    if Enum.any?(places, &(&1["fact"] == "place" and &1["id"] == "valley_inn")) do
      torch = Enum.find(Characters.item_catalogue(), &(&1["id"] == "torch"))

      List.flatten([
        container("bar_counter", "bar counter", "valley_inn"),
        container("chest", "chest", "valley_inn"),
        %{"fact" => "closed", "thing" => "chest"},
        %{
          "fact" => "thing",
          "id" => "torch",
          "name" => torch["name"],
          "kind" => "item",
          "copper_value" => torch["copper_value"]
        },
        %{"fact" => "at", "thing" => "torch", "place" => "chest", "quantity" => 1}
      ])
    else
      []
    end
  end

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

  # The ids of the containers already booked in `booked`, and the default
  # stock containers of the sellers in it (a character map is a seller too).
  defp container_ids(booked) do
    facts = for(f <- booked, do: Map.get(f, :payload, f))
    things = for(%{"fact" => "thing", "kind" => "container", "id" => id} <- facts, do: id)
    sellers = for(%{id: id, definition: %{"stock" => stock}} <- booked, is_list(stock), do: id)
    things ++ Enum.map(sellers, &"#{&1}_stock")
  end
end
