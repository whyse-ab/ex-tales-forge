defmodule TalesForge.World.Locations.MapViewTest do
  # Issue #1066: the read model of the play page Map tab.
  use ExUnit.Case, async: true

  alias TalesForge.World
  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Pack, as: LocationPack
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions
  alias TalesForge.World.Pack

  defp world(grid_id, cell, facing) do
    "tin_valley"
    |> Pack.materialize(["hierarchical_locations"])
    |> Map.put("adventure_id", "tin_valley")
    |> Map.put("character", %{"id" => "pc"})
    |> Map.put("location_id", grid_id)
    |> Positions.put("pc", %Position{grid_id: grid_id, cell: cell, facing: facing})
  end

  defp grid(id), do: LocationPack.grid(LocationPack.grids("tin_valley"), id, 0)

  for {grid_id, {x, y}, facing, door} <- [
        {"valley_inn", {9, 5}, :s, nil},
        {"tin_valley_village", {2, 4}, :e, {"valley_inn", 2, 3}},
        {"tin_valley_region", {5, 11}, :n, {"tin_valley_village", 5, 10}}
      ] do
    test "#{grid_id} gives 400 cells, the player cell and facing, doors and the used legend" do
      map =
        World.map_view(world(unquote(grid_id), {unquote(x), unquote(y), 0}, unquote(facing)), %{})

      assert length(map.cells) == 400
      assert map.player == %{x: unquote(x), y: unquote(y), facing: unquote(facing)}

      used = map.cells |> Enum.map(& &1.kind) |> Enum.uniq() |> Enum.sort()
      assert map.legend |> Enum.map(& &1.kind) |> Enum.sort() == used

      for %{x: px, y: py} = place <- map.places do
        assert Enum.find(map.cells, &(&1.x == px and &1.y == py)).label == place.name
        assert Grid.at(grid(unquote(grid_id)), {px, py, 0})
      end

      case unquote(Macro.escape(door)) do
        {id, dx, dy} -> assert %{id: ^id, x: ^dx, y: ^dy} = Enum.find(map.places, &(&1.id == id))
        nil -> :ok
      end
    end
  end

  test "the region map marks the village and the mine workings" do
    map = World.map_view(world("tin_valley_region", {5, 11, 0}, :n), %{})
    ids = Enum.map(map.places, & &1.id)
    assert "tin_valley_village" in ids
    assert "mine_workings" in ids
  end

  test "a place with no grid gives nil" do
    w = "valley_inn" |> world({9, 5, 0}, :s) |> Map.put("location_id", "mine_workings")
    assert World.map_view(w, %{}) == nil
  end

  test "a stranger has no name, a known character has an initial, and hidden things never show" do
    w =
      world("valley_inn", {9, 5, 0}, :s)
      |> Positions.put("brenna", %Position{grid_id: "valley_inn", cell: {10, 5, 0}, facing: :w})
      |> Positions.put("stranger", %Position{grid_id: "valley_inn", cell: {8, 5, 0}, facing: :e})
      |> Positions.put("away", %Position{
        grid_id: "tin_valley_village",
        cell: {3, 4, 0},
        facing: :e
      })
      |> Map.put("containers", %{"chest" => %{"hidden" => true, "location_id" => "valley_inn"}})

    map = World.map_view(w, %{"brenna" => "Brenna Holt"})

    assert Enum.sort_by(map.characters, & &1.x) == [
             %{x: 8, y: 5, initial: nil},
             %{x: 10, y: 5, initial: "B"}
           ]

    refute inspect(map) =~ "chest"
    refute inspect(map) =~ "Brenna"
  end

  test "it reads positions in their stored JSON form" do
    w = world("valley_inn", {9, 5, 0}, :s) |> Positions.Json.json()
    assert %{player: %{x: 9, y: 5}} = World.map_view(w, %{})
  end
end
