defmodule TalesForge.World.Locations.Entrances do
  @moduledoc """
  The lettered entrances of a grid for the Map tab (#1068). Pure.

  An entrance is a place on its door cell in this grid, or a cell whose legend item
  is a proper name (it starts with an uppercase letter, such as `Inn yard`).
  Entrances get the letters `A`, `B`, `C` ... in `{y, x}` order, then by
  name, so the letters are the same for the same grid.
  """

  alias TalesForge.World.Locations.Grid

  @type t :: %{id: String.t(), name: String.t(), letter: String.t(), x: integer(), y: integer()}

  @doc "The entrances of `grid` in `world`, in letter order."
  @spec of(map(), Grid.t()) :: [t()]
  def of(world, %Grid{} = grid) do
    doors = Map.new(door_places(world, grid), &{{&1.x, &1.y}, &1})

    grid
    |> named()
    |> Map.merge(doors)
    |> Map.values()
    |> Enum.sort_by(&{&1.y, &1.x, &1.name})
    |> Enum.with_index(fn place, i -> Map.put(place, :letter, <<?A + i>>) end)
  end

  # Cells whose legend item is a proper name, by {x, y}.
  defp named(grid) do
    for {{x, y, _z}, %{item: kind}} <- grid.cells,
        kind =~ ~r/^\p{Lu}/u,
        into: %{},
        do: {{x, y}, %{id: kind, name: kind, x: x, y: y}}
  end

  defp door_places(%{"locations" => %{} = locations}, %Grid{id: id, z: 0}) do
    for {place_id, %{"parent" => ^id, "at" => [x, y]} = place} <- locations,
        is_integer(x) and is_integer(y),
        do: %{id: place_id, name: Map.get(place, "name", place_id), x: x, y: y}
  end

  defp door_places(_world, _grid), do: []
end
