defmodule TalesForge.World.Locations.ChildDoors do
  @moduledoc """
  Child places as doors on their parent's grid (#1059). A child's cell comes
  from the place tree (`parent` + `at`). Pure.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Landing
  alias TalesForge.World.Locations.Pack
  alias TalesForge.World.Locations.Position

  @doc """
  The start position on `location_id`'s grid: the main door, else the first
  child's `at` cell (the starting place's child first), else the first
  walkable cell. Nil when the place has no grid.
  """
  @spec start(map(), %{String.t() => [Grid.t()]}, String.t() | nil) :: Position.t() | nil
  def start(world, grids, location_id) do
    case Pack.grid(grids, location_id, 0) do
      %Grid{} = grid ->
        Position.start(grid) || first_child_start(world, grid, location_id) ||
          Landing.first_walkable(grid)

      nil ->
        nil
    end
  end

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
      put(world, id, Landing.land(grid, coord))
    else
      _other -> settle(world, grids, {id, to})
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

  defp first_child_start(world, grid, parent_id) do
    case chosen_child(world, grid, parent_id) do
      {_id, coord} -> Landing.land(grid, coord)
      nil -> nil
    end
  end

  defp chosen_child(world, grid, parent_id) do
    locations = Map.get(world, "locations", %{})
    preferred = Map.get(world, "starting_location_id")

    children =
      for {id, %{"parent" => ^parent_id, "at" => [x, y]}} <- locations,
          is_integer(x) and is_integer(y),
          match?(%{blocks: false}, Grid.at(grid, {x, y, 0})),
          do: {id, {x, y, 0}}

    Enum.find(children, fn {id, _coord} -> id == preferred end) ||
      children |> Enum.sort_by(&elem(&1, 0)) |> List.first()
  end

  defp settle(world, grids, {id, to}) do
    case get(world, id) do
      %Position{grid_id: ^to} -> world
      _other -> put(world, id, start(world, grids, to))
    end
  end

  defp get(world, id), do: world |> Map.get("positions", %{}) |> Map.get(id)

  defp put(world, id, nil), do: Map.update(world, "positions", %{}, &Map.delete(&1, id))

  defp put(world, id, %Position{} = pos),
    do: Map.update(world, "positions", %{id => pos}, &Map.put(&1, id, pos))
end
