defmodule TalesForge.World.Locations.Around do
  @moduledoc """
  The "Around you" line of `/look` (#1059): what the character sees around it
  on its grid, with compass direction and distance in metres. Child doors show
  the child place name, and the door the character stands on is "behind you".
  Pure.

  The view is the one of `TalesForge.World.Locations.Surroundings`, plus the
  child doors: floor, wall, house, muddy street and village edge are not
  listed unless the cell is a child door.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Seen
  alias TalesForge.World.Locations.Sight
  alias TalesForge.World.Locations.TerrainEvents

  @unlisted [
    "floor",
    "wall",
    "house",
    "muddy street",
    "village edge",
    "valley road",
    "tin hills",
    "pine woods",
    "creek",
    "scree"
  ]

  @doc """
  One "Around you: ..." line for `/look`, with compass direction and distance
  in metres. `doors` maps grid coords to child place names. At region scale,
  also names the terrain underfoot. Nil when nothing is listed.
  """
  @spec around_line(Grid.t(), Position.t(), %{Grid.coord() => String.t()}) :: String.t() | nil
  def around_line(%Grid{} = grid, %Position{} = pos, doors \\ %{}) do
    TerrainEvents.with_underfoot(grid, pos, format_around(of(grid, pos, doors), pos.cell))
  end

  defp format_around([], _origin), do: nil

  defp format_around(seen, origin) do
    parts = Enum.map_join(seen, "; ", &around_item(&1, origin))
    "Around you: " <> parts <> "."
  end

  @doc """
  The items the character at `pos` sees, nearest first in each direction,
  with child `doors` named by their child place.
  """
  @spec of(Grid.t(), Position.t(), %{Grid.coord() => String.t()}) :: [Seen.t()]
  def of(%Grid{} = grid, %Position{} = pos, doors \\ %{}) do
    grid
    |> Sight.view(pos.cell)
    |> Enum.filter(&listed?({grid, pos}, &1, doors))
    |> Enum.map(&seen({grid, pos}, &1, doors))
    |> Sight.nearest(pos)
  end

  defp around_item(%Seen{item: item, cell: cell}, cell),
    do: "#{item} door behind you, 0 m"

  defp around_item(%Seen{item: item, distance_m: dist, cell: cell}, origin),
    do: "#{item} to the #{compass_dir(origin, cell)}, #{metres(dist)} m"

  defp compass_dir({px, py, _pz}, {x, y, _z}) do
    {dx, dy} = {x - px, y - py}

    cond do
      abs(dy) >= abs(dx) and dy < 0 -> "north"
      abs(dy) >= abs(dx) -> "south"
      dx > 0 -> "east"
      true -> "west"
    end
  end

  defp listed?({grid, pos}, cell, doors) do
    Map.has_key?(doors, cell) or
      (cell != pos.cell and Grid.at(grid, cell).item not in @unlisted)
  end

  defp metres(m) when m == trunc(m), do: Integer.to_string(trunc(m))
  defp metres(m), do: Float.to_string(m)

  defp seen({grid, pos}, {x, y, _z} = cell, doors) do
    {px, py, _pz} = pos.cell
    {dx, dy} = {x - px, y - py}
    distance = Float.round(:math.sqrt(dx * dx + dy * dy) * grid.cell_m * 2) / 2

    %Seen{
      item: item(grid, cell, doors),
      dir: seen_dir(pos, cell, {dx, dy}),
      distance_m: distance,
      cell: cell
    }
  end

  defp item(grid, cell, doors), do: Map.get(doors, cell) || Grid.at(grid, cell).item

  defp seen_dir(%Position{cell: cell}, cell, _delta), do: :behind
  defp seen_dir(pos, _cell, {dx, dy}), do: Sight.dir(pos.facing, dx, dy)
end
