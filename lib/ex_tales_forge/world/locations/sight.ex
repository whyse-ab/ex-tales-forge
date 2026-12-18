defmodule TalesForge.World.Locations.Sight do
  @moduledoc """
  Shared sight helpers for what a character sees on its grid
  (`TalesForge.World.Locations.Surroundings`, `TalesForge.World.Locations.Around`).
  Pure.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Seen

  @order %{ahead: 0, right: 1, behind: 2, left: 3}
  @forward %{n: {0, -1}, e: {1, 0}, s: {0, 1}, w: {-1, 0}}
  @right %{n: {1, 0}, e: {0, 1}, s: {-1, 0}, w: {0, -1}}

  @doc "The nearest cell of each item in each direction, sorted by direction, distance and item."
  @spec nearest([Seen.t()], Position.t()) :: [Seen.t()]
  def nearest(seen, pos) do
    seen
    |> Enum.group_by(&{&1.item, &1.dir})
    |> Enum.map(fn {_key, all} -> Enum.min_by(all, &{squared(pos.cell, &1.cell), &1.cell}) end)
    |> Enum.sort_by(&{@order[&1.dir], &1.distance_m, &1.item})
  end

  defp squared({px, py, _pz}, {x, y, _z}), do: (x - px) * (x - px) + (y - py) * (y - py)

  @doc "Which way `{dx, dy}` lies from a character facing `facing`: ahead, right, behind or left."
  @spec dir(Position.facing(), integer(), integer()) :: Seen.dir()
  def dir(facing, dx, dy) do
    {fx, fy} = @forward[facing]
    {rx, ry} = @right[facing]
    ahead = dx * fx + dy * fy
    right = dx * rx + dy * ry

    cond do
      abs(ahead) >= abs(right) and ahead > 0 -> :ahead
      abs(ahead) >= abs(right) -> :behind
      right > 0 -> :right
      true -> :left
    end
  end

  # Flood fill through cells that aren't opaque; opaque cells on the edge are seen.
  @doc "The cells the character at `start` sees: flood fill through cells that are not opaque, plus the opaque cells on the edge."
  @spec view(Grid.t(), Grid.coord()) :: [Grid.coord()]
  def view(grid, start), do: flood(grid, [start], MapSet.new([start]))

  defp flood(_grid, [], seen), do: MapSet.to_list(seen)

  defp flood(grid, [cell | rest], seen) do
    new = Enum.filter(neighbours(grid, cell), &(not MapSet.member?(seen, &1)))
    seen = Enum.reduce(new, seen, &MapSet.put(&2, &1))
    flood(grid, rest ++ Enum.reject(new, &Grid.at(grid, &1).opaque), seen)
  end

  defp neighbours(grid, cell) do
    Position.compass()
    |> Enum.map(&Position.neighbour(cell, &1))
    |> Enum.filter(&Grid.at(grid, &1))
  end
end
