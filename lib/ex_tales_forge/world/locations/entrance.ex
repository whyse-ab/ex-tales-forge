defmodule TalesForge.World.Locations.Entrance do
  @moduledoc """
  Child places as doors on their parent's grid (#1059). A child's cell comes
  from the place tree (`parent` + `at`). Pure.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Landing
  alias TalesForge.World.Locations.Pack
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions
  alias TalesForge.World.Locations.Start

  @doc """
  The start position on `location_id`'s grid: the main door, else the first
  child's `at` cell (the starting place's child first), else the first
  walkable cell. Nil when the place has no grid.
  """
  @spec start(map(), %{String.t() => [Grid.t()]}, String.t() | nil) :: Position.t() | nil
  defdelegate start(world, grids, location_id), to: Start, as: :door

  @doc """
  The world with character `id` moved from `from` to `to`: when `from` is a
  child of `to` and `to` has a grid, stands on `from`'s `at` cell facing the
  first walkable neighbour (south, east, west, north); otherwise settles on `to`.
  """
  @spec land(
          map(),
          %{String.t() => [Grid.t()]},
          {String.t(), String.t() | nil, String.t() | nil}
        ) :: map()
  def land(world, grids, {id, from, to}) do
    with %Grid{} = grid <- Pack.grid(grids, to, 0),
         {:ok, coord} <- child_coord(world, from, to),
         %{blocks: false} <- Grid.at(grid, coord) do
      Positions.put(world, id, Landing.land(grid, coord))
    else
      _other -> Positions.settle(world, grids, {id, to})
    end
  end

  defp child_coord(world, from, to) when is_binary(from) and is_binary(to) do
    case get_in(world, ["locations", from]) do
      %{"parent" => ^to, "at" => [x, y]} when is_integer(x) and is_integer(y) -> {:ok, {x, y, 0}}
      %{"parent" => parent} when is_binary(parent) -> child_coord(world, parent, to)
      _other -> :error
    end
  end

  defp child_coord(_world, _from, _to), do: :error
end
