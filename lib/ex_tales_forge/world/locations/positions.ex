defmodule TalesForge.World.Locations.Positions do
  @moduledoc """
  Where each character stands in its place's grid (docs/design-locations.md,
  step 2): `world_state["positions"]`, a `%Position{}` per character id (the
  player character and the GM characters alike). Pure.

  The positions are `%Position{}` structs everywhere inside the app; they
  are parsed and written only at the world_state boundary
  (`TalesForge.World.Locations.Positions.Json`).

  A character whose place has a grid and that has no position there yet
  stands on the main door, facing in (`settle/3`); a character whose place
  has no grid has no position.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Pack
  alias TalesForge.World.Locations.Position

  @key "positions"

  @typedoc "Positions by character id."
  @type t :: %{String.t() => Position.t()}

  @doc "Where character `id` stands, or nil."
  @spec get(map(), String.t()) :: Position.t() | nil
  def get(world, id), do: world |> Map.get(@key, %{}) |> Map.get(id)

  @doc "The world with character `id` at `pos`, or without a position (nil)."
  @spec put(map(), String.t(), Position.t() | nil) :: map()
  def put(world, id, nil), do: Map.update(world, @key, %{}, &Map.delete(&1, id))

  def put(world, id, %Position{} = pos),
    do: Map.update(world, @key, %{id => pos}, &Map.put(&1, id, pos))

  @doc """
  The world with character `id` placed in `location_id`: its stored position
  when it is on that place's grid, else the grid's start (the main door,
  the first child's `at` cell, or the first walkable cell), else no position.
  """
  @spec settle(map(), %{String.t() => [Grid.t()]}, {String.t(), String.t() | nil}) :: map()
  def settle(world, grids, {id, location_id}) do
    case get(world, id) do
      %Position{grid_id: ^location_id} -> world
      _other -> put(world, id, start(world, grids, location_id))
    end
  end

  @doc """
  The world with character `id` moved from `from` to `to`: when `from` is a
  child of `to` and `to` has a grid, stands on `from`'s `at` cell facing the
  first walkable neighbour (south, east, west, north); otherwise settles on `to`.
  """
  @spec land(map(), %{String.t() => [Grid.t()]}, {String.t(), String.t() | nil, String.t() | nil}) ::
          map()
  def land(world, grids, {id, from, to}) do
    with %Grid{} = grid <- Pack.grid(grids, to, 0),
         {:ok, coord} <- child_coord(world, from, to),
         %{blocks: false} <- Grid.at(grid, coord) do
      put(world, id, Position.land(grid, coord))
    else
      _other -> settle(world, grids, {id, to})
    end
  end

  defp start(world, grids, location_id) do
    case Pack.grid(grids, location_id, 0) do
      %Grid{} = grid ->
        Position.start(grid) || first_child_start(world, grid, location_id) ||
          Position.first_walkable(grid)

      nil ->
        nil
    end
  end

  defp child_coord(world, from, to) when is_binary(from) and is_binary(to) do
    case get_in(world, ["locations", from]) do
      %{"parent" => ^to, "at" => [x, y]} when is_integer(x) and is_integer(y) -> {:ok, {x, y, 0}}
      _other -> :error
    end
  end

  defp child_coord(_world, _from, _to), do: :error

  defp first_child_start(world, grid, parent_id) do
    locations = Map.get(world, "locations", %{})
    preferred = Map.get(world, "starting_location_id")

    children =
      for {id, %{"parent" => ^parent_id, "at" => [x, y]}} <- locations,
          is_integer(x) and is_integer(y),
          match?(%{blocks: false}, Grid.at(grid, {x, y, 0})),
          do: {id, {x, y, 0}}

    chosen =
      Enum.find(children, fn {id, _coord} -> id == preferred end) ||
        children |> Enum.sort_by(&elem(&1, 0)) |> List.first()

    case chosen do
      {_id, coord} -> Position.land(grid, coord)
      nil -> nil
    end
  end
end

defmodule TalesForge.World.Locations.Positions.Json do
  @moduledoc """
  The JSON form of `world_state["positions"]` (`TalesForge.World.Locations.Positions`),
  used only at the world_state boundary (`TalesForge.Game.Schemas.WorldState`
  load and dump). Inside the app a position is always a `%Position{}`; a
  stored position with a missing or bad field fails loudly here.
  """

  alias TalesForge.World.Locations.Position

  @key "positions"
  @facings %{"n" => :n, "e" => :e, "s" => :s, "w" => :w}

  @doc """
  A stored world with its positions parsed into `%Position{}` structs.
  Raises on a bad position.

      iex> TalesForge.World.Locations.Positions.Json.parse(%{"positions" => %{"pc" => %{"grid_id" => "inn", "cell" => [9, 1, 0], "facing" => "s"}}})
      %{"positions" => %{"pc" => %TalesForge.World.Locations.Position{grid_id: "inn", cell: {9, 1, 0}, facing: :s}}}
  """
  @spec parse(map()) :: map()
  def parse(%{@key => %{} = stored} = world),
    do: %{world | @key => Map.new(stored, fn {id, pos} -> {id, from_map(pos)} end)}

  def parse(world), do: world

  @doc "A world with its positions in their JSON form (the inverse of `parse/1`)."
  @spec json(map()) :: map()
  def json(%{@key => %{} = positions} = world),
    do: %{world | @key => Map.new(positions, fn {id, pos} -> {id, to_map(pos)} end)}

  def json(world), do: world

  @doc """
  The JSON form of one position. A position that is already in its JSON form
  (an admin edit of the world as JSON) is checked and kept.
  """
  @spec to_map(Position.t() | map()) :: map()
  def to_map(%{} = stored) when not is_struct(stored), do: stored |> from_map() |> to_map()

  def to_map(%Position{grid_id: grid_id, cell: {x, y, z}, facing: facing}),
    do: %{"grid_id" => grid_id, "cell" => [x, y, z], "facing" => Atom.to_string(facing)}

  defp from_map(%{"grid_id" => grid_id, "cell" => [x, y, z], "facing" => facing})
       when is_binary(grid_id) and is_integer(x) and is_integer(y) and is_integer(z),
       do: %Position{grid_id: grid_id, cell: {x, y, z}, facing: Map.fetch!(@facings, facing)}

  defp from_map(other), do: raise(ArgumentError, "bad stored position: #{inspect(other)}")
end

defimpl Jason.Encoder, for: TalesForge.World.Locations.Position do
  def encode(pos, opts),
    do: Jason.Encode.map(TalesForge.World.Locations.Positions.Json.to_map(pos), opts)
end

defmodule TalesForge.World.Locations.View do
  @moduledoc """
  The grid a character stands in and its stored position there
  (`TalesForge.World.Locations.Positions`), read from the pack of the world's
  adventure.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Pack
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Positions

  @doc "The grid character `id` stands in and its position there, or nil."
  @spec of(map(), String.t() | nil) :: {Grid.t(), Position.t()} | nil
  def of(world, id) do
    with %Position{grid_id: grid_id, cell: {_x, _y, z}} = pos <- Positions.get(world, id),
         adventure_id when is_binary(adventure_id) <- world["adventure_id"],
         %Grid{} = grid <- adventure_id |> Pack.grids() |> Pack.grid(grid_id, z) do
      {grid, pos}
    end
  end
end
