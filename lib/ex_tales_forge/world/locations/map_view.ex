defmodule TalesForge.World.Locations.MapView do
  @moduledoc """
  The read model of the play page Map tab (#1066): the grid that the player
  character stands in, with its position and facing, the lettered entrances,
  the numbered characters that it sees, and the terrain legend kinds that the
  map uses (#1068). Pure.

  Entrances come from `TalesForge.World.Locations.Entrances`. Each other character in sight gets a number `1`, `2`, `3` ... in
  `{y, x}` order, then by id. Numbers are per map view, not stable ids. The
  terrain legend leaves out the kinds that show only on entrance cells, so
  each entrance shows once in the legend, as its letter.

  The map shows only grid cells and characters. Containers, items and
  secrets are not on the grid, so the map never draws them. A character
  shows only on a cell that the player character sees (`Sight.view/2`).
  A character that the player character does not know has no name: the page
  shows it as a stranger (decision 0068).
  """

  alias TalesForge.World.Locations.Entrances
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
          places: [
            %{id: String.t(), name: String.t(), letter: String.t(), x: integer(), y: integer()}
          ],
          characters: [
            %{x: integer(), y: integer(), number: pos_integer(), name: String.t() | nil}
          ],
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
    places = Entrances.of(world, grid)
    labels = Map.new(places, &{{&1.x, &1.y}, &1.name})
    cells = cells(grid, labels)

    %__MODULE__{
      grid_id: grid.id,
      scale: grid.scale,
      cells: cells,
      player: %{x: x, y: y, facing: pos.facing},
      places: places,
      characters: characters(world, {grid, pos}, who),
      legend: legend(cells)
    }
  end

  defp cells(grid, labels) do
    for y <- 0..(Grid.size() - 1), x <- 0..(Grid.size() - 1) do
      cell = Grid.at(grid, {x, y, grid.z})
      %{x: x, y: y, char: cell.char, kind: cell.item, label: labels[{x, y}]}
    end
  end

  # Terrain kinds only: an entrance shows in the legend as its letter.
  defp legend(cells),
    do: for(cell <- cells, cell.label == nil, uniq: true, do: %{char: cell.char, kind: cell.kind})

  defp characters(world, {grid, pos}, {pc, known}) do
    seen = grid |> Sight.view(pos.cell) |> MapSet.new()

    for {id, %Position{cell: {x, y, _z}} = other} <- Map.get(world, "positions", %{}),
        id != pc and in_sight?(other, grid, seen) do
      {{y, x, id}, known[id]}
    end
    |> Enum.sort()
    |> Enum.with_index(&number/2)
  end

  defp number({{y, x, _id}, name}, i), do: %{x: x, y: y, number: i + 1, name: name}

  defp in_sight?(%Position{grid_id: id, cell: cell}, %Grid{id: id}, seen),
    do: MapSet.member?(seen, cell)

  defp in_sight?(_other, _grid, _seen), do: false
end
