defmodule TalesForge.World.Locations.MapView do
  @moduledoc """
  The read model of the play page Map tab (#1066): the grid that the player
  character stands in, with its position and facing, the child places on
  their door cells, the other characters that it sees, and the legend kinds
  that the map uses. Pure.

  The map shows only grid cells and characters. Containers, items and
  secrets are not on the grid, so the map never draws them. A character
  shows only on a cell that the player character sees (`Sight.view/2`).
  A character that the player character does not know has no initial.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Pack
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions
  alias TalesForge.World.Locations.Sight
  alias TalesForge.World.Locations.View

  defstruct grid_id: nil,
            scale: nil,
            cells: [],
            player: nil,
            places: [],
            characters: [],
            legend: []

  @type cell :: %{
          x: integer(),
          y: integer(),
          char: String.t(),
          kind: String.t(),
          label: String.t() | nil
        }
  @type t :: %__MODULE__{
          grid_id: String.t(),
          scale: String.t(),
          cells: [cell()],
          player: %{x: integer(), y: integer(), facing: Position.facing()},
          places: [%{id: String.t(), name: String.t(), x: integer(), y: integer()}],
          characters: [%{x: integer(), y: integer(), initial: String.t() | nil}],
          legend: [%{char: String.t(), kind: String.t()}]
        }

  @doc """
  The map of the player character's grid, or nil when its place has no grid.
  `known` holds the names of the characters that the player character
  knows, by id.
  """
  @spec of(map(), %{String.t() => String.t()}) :: t() | nil
  def of(world, known) do
    pc = get_in(world, ["character", "id"])
    world = world |> Positions.Json.json() |> Positions.Json.parse() |> settle(pc)

    case View.of(world, pc) do
      {grid, pos} -> build(world, {grid, pos}, {pc, known})
      nil -> nil
    end
  end

  # A new game has no stored position yet: the player character stands where
  # `Positions.settle/3` puts it, as the first turn does.
  defp settle(%{"adventure_id" => adventure_id, "location_id" => location_id} = world, pc)
       when is_binary(adventure_id) and is_binary(pc),
       do: Positions.settle(world, Pack.grids(adventure_id), {pc, location_id})

  defp settle(world, _pc), do: world

  defp build(world, {grid, %Position{cell: {x, y, _z}} = pos}, who) do
    places = places(world, grid)
    labels = Map.new(places, &{{&1.x, &1.y}, &1.name})
    cells = cells(grid, labels)

    %__MODULE__{
      grid_id: grid.id,
      scale: grid.scale,
      cells: cells,
      player: %{x: x, y: y, facing: pos.facing},
      places: places,
      characters: characters(world, {grid, pos}, who),
      legend: cells |> Enum.map(&%{char: &1.char, kind: &1.kind}) |> Enum.uniq()
    }
  end

  defp cells(grid, labels) do
    for y <- 0..(Grid.size() - 1), x <- 0..(Grid.size() - 1) do
      cell = Grid.at(grid, {x, y, grid.z})
      %{x: x, y: y, char: cell.char, kind: cell.item, label: labels[{x, y}]}
    end
  end

  defp places(%{"locations" => %{} = locations}, %Grid{id: id, z: 0}) do
    for {child, %{"parent" => ^id, "at" => [x, y]} = place} <- locations,
        is_integer(x) and is_integer(y) do
      %{id: child, name: Map.get(place, "name", child), x: x, y: y}
    end
    |> Enum.sort_by(&{&1.y, &1.x})
  end

  defp places(_world, _grid), do: []

  defp characters(world, {grid, pos}, {pc, known}) do
    seen = grid |> Sight.view(pos.cell) |> MapSet.new()

    for {id, other} <- Map.get(world, "positions", %{}),
        id != pc and in_sight?(other, grid, seen),
        do: marker(other, known[id])
  end

  defp marker(%Position{cell: {x, y, _z}}, name), do: %{x: x, y: y, initial: initial(name)}

  defp in_sight?(%Position{grid_id: id, cell: cell}, %Grid{id: id}, seen),
    do: MapSet.member?(seen, cell)

  defp in_sight?(_other, _grid, _seen), do: false

  defp initial(name) when is_binary(name) and name != "", do: String.first(name)
  defp initial(_unknown), do: nil
end
