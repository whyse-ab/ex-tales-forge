defmodule TalesForge.AdventureIds do
  @moduledoc """
  Adventure content ids from the loaded adventure, for generic mechanic tests (#1266).
  """

  alias TalesForge.World.Pack

  @adventure "tin_valley"

  def adventure_id, do: @adventure

  def adventure(features \\ []), do: Pack.load(@adventure, features)

  def player_id, do: adventure().player_character["id"]

  def start_place_id, do: adventure().starting_location_id

  def place(id, features \\ []), do: Map.fetch!(adventure(features).locations, id)

  def place_name(id, features \\ []), do: place(id, features)["name"]

  def parent_place_id(id \\ nil), do: place(id || start_place_id())["parent"]

  defp sibling_place_ids do
    parent = parent_place_id()
    start = start_place_id()

    for {id, loc} <- adventure().locations, loc["parent"] == parent, id != start, do: id
  end

  def sibling_place_id, do: sibling_place_ids() |> Enum.sort() |> hd()

  @doc "The keeper of the start place: the trader who is present at the start."
  def keeper_id, do: place(start_place_id())["keeper"]

  def present_character_ids, do: adventure().initial_present_npc_ids

  @doc "The features of a new game, for places and characters that a game has."
  def game_features, do: TalesForge.World.Features.for_new_session()

  @doc "The id of the place whose name or alias is `term`, in a new game's adventure."
  def place_id_called(term) do
    term = String.downcase(term)

    Enum.find_value(adventure(game_features()).locations, fn {id, loc} ->
      names = [loc["name"] | List.wrap(loc["aliases"])]
      if Enum.any?(names, &(String.downcase(&1) == term)), do: id
    end)
  end

  def character(id, features \\ []), do: Enum.find(adventure(features).npcs, &(&1["id"] == id))

  def character_ids(features \\ []), do: Enum.map(adventure(features).npcs, & &1["id"])

  defp inventory(id), do: List.wrap(character(id)["stock"])

  defp player_items, do: adventure().player_character["inventory"]

  def player_item_ids, do: Enum.map(player_items(), & &1["id"])

  @doc "The id of the item in the player character's inventory with the item name `name`."
  def player_item_id(name), do: Enum.find(player_items(), &(&1["name"] == name))["id"]

  @doc "The id of the inventory item of `character_id` with the item name `name`."
  def inventory_item_id(character_id, name) do
    Enum.find(inventory(character_id), &(&1["name"] == name))["id"]
  end
end
