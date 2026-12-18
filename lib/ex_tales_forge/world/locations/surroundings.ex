defmodule TalesForge.World.Locations.Seen do
  @moduledoc "One item a character sees, which way and how far (`TalesForge.World.Locations.Surroundings`)."

  defstruct item: nil, dir: nil, distance_m: 0.0, cell: nil

  @type dir :: :ahead | :right | :behind | :left
  @type t :: %__MODULE__{
          item: String.t(),
          dir: dir(),
          distance_m: float(),
          cell: TalesForge.World.Locations.Grid.coord()
        }
end

defmodule TalesForge.World.Locations.Surroundings do
  @moduledoc """
  What a character sees around it in its grid (docs/design-locations.md,
  step 1). Pure.

  The view is the area reachable from the character's cell through cells
  that aren't `opaque`, plus the opaque cells on its edge (so a wall or a
  closed door stops the view, a table or a window doesn't). No line of
  sight yet. Each item is placed ahead, right, behind or left of the facing
  by its larger offset, with the straight-line distance in metres rounded
  to 0.5 m; the nearest cell of each item in each direction is kept.
  Floor and wall are not listed.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Seen

  @unlisted ["floor", "wall", "house", "muddy street", "village edge"]
  @order %{ahead: 0, right: 1, behind: 2, left: 3}
  @forward %{n: {0, -1}, e: {1, 0}, s: {0, 1}, w: {-1, 0}}
  @right %{n: {1, 0}, e: {0, 1}, s: {-1, 0}, w: {0, -1}}

  @doc """
  The items the character at `pos` sees, nearest first in each direction.
  `doors` maps grid coords to child place names, so child doors show the
  child place's name instead of the legend item.
  """
  @spec of(Grid.t(), Position.t(), %{Grid.coord() => String.t()}) :: [Seen.t()]
  def of(%Grid{} = grid, %Position{} = pos, doors \\ %{}) do
    grid
    |> view(pos.cell)
    |> Enum.filter(&listed?({grid, pos}, &1, doors))
    |> Enum.map(&seen({grid, pos}, &1, doors))
    |> nearest(pos)
  end

  @doc """
  One "Around you: ..." line for `/look`, built from `of/3`, with compass
  direction and distance in metres. Nil when nothing is listed.
  """
  @spec around_line(Grid.t(), Position.t(), %{Grid.coord() => String.t()}) :: String.t() | nil
  def around_line(%Grid{} = grid, %Position{} = pos, doors \\ %{}) do
    case of(grid, pos, doors) do
      [] ->
        nil

      seen ->
        parts = Enum.map_join(seen, "; ", &around_item(&1, pos.cell))
        "Around you: " <> parts <> "."
    end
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

  defp nearest(seen, pos) do
    seen
    |> Enum.group_by(&{&1.item, &1.dir})
    |> Enum.map(fn {_key, all} -> Enum.min_by(all, &{squared(pos.cell, &1.cell), &1.cell}) end)
    |> Enum.sort_by(&{@order[&1.dir], &1.distance_m, &1.item})
  end

  @doc """
  The surroundings as prompt lines.

      iex> TalesForge.World.Locations.Surroundings.text([%TalesForge.World.Locations.Seen{item: "open hearth", dir: :ahead, distance_m: 6.0}])
      "ahead: open hearth 6 m"
  """
  @spec text([Seen.t()]) :: String.t()
  def text(seen) do
    seen
    |> Enum.chunk_by(& &1.dir)
    |> Enum.map_join("\n", fn [first | _] = same ->
      "#{first.dir}: " <> Enum.map_join(same, ", ", &item_text/1)
    end)
  end

  defp item_text(seen), do: "#{seen.item} #{metres(seen.distance_m)} m"

  defp metres(m) when m == trunc(m), do: Integer.to_string(trunc(m))
  defp metres(m), do: Float.to_string(m)

  defp seen({grid, pos}, {x, y, _z} = cell, doors) do
    {px, py, _pz} = pos.cell
    {dx, dy} = {x - px, y - py}
    distance = Float.round(:math.sqrt(dx * dx + dy * dy) * grid.cell_m * 2) / 2
    item = Map.get(doors, cell) || Grid.at(grid, cell).item

    %Seen{
      item: item,
      dir: if(cell == pos.cell, do: :behind, else: dir(pos.facing, dx, dy)),
      distance_m: distance,
      cell: cell
    }
  end

  defp squared({px, py, _pz}, {x, y, _z}), do: (x - px) * (x - px) + (y - py) * (y - py)

  defp dir(facing, dx, dy) do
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
  defp view(grid, start), do: flood(grid, [start], MapSet.new([start]))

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

defmodule TalesForge.World.Locations.Prompt do
  @moduledoc """
  The surroundings line block for the GM prompt (docs/design-locations.md):
  what the player character sees from its stored position
  (`TalesForge.World.Locations.Positions`), recomputed every turn.
  """

  alias TalesForge.World.Locations.Surroundings
  alias TalesForge.World.Locations.View

  @doc "What the player character sees, as prompt lines; nil when it has no position."
  @spec surroundings(map()) :: String.t() | nil
  def surroundings(world) do
    case View.of(world, get_in(world, ["character", "id"])) do
      {grid, pos} -> grid |> Surroundings.of(pos) |> Surroundings.text()
      nil -> nil
    end
  end
end

defmodule TalesForge.World.Locations.Spots do
  @moduledoc """
  The spots in the player character's room: the legend items on its grid
  that it can walk to (docs/design-locations.md, step 2). Put in the intent
  context as `"spots"` only when the character has a grid position
  with every name of them as `"spot_names"`
  (`TalesForge.World.Locations.Target.names/1`), so Jev can read "I walk to the hearth" as a move to a
  spot, and contexts without a grid stay as they were.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Pack
  alias TalesForge.World.Locations.Positions
  alias TalesForge.World.Locations.Target
  alias TalesForge.World.Locations.View

  @unlisted ["floor", "wall"]

  @doc "The context with `\"spots\"` when the player character stands in a grid."
  @spec put(map(), map()) :: map()
  def put(context, world) do
    case world |> placed() |> View.of(get_in(world, ["character", "id"])) do
      {grid, _pos} ->
        Map.merge(context, %{"spots" => names(grid), "spot_names" => Target.names(grid)})

      _none ->
        context
    end
  end

  # The world with the player character settled on its place's grid.
  defp placed(%{"adventure_id" => adventure_id, "character" => %{"id" => id}} = world),
    do: Positions.settle(world, Pack.grids(adventure_id), {id, world["location_id"]})

  defp placed(world), do: world

  @doc "The distinct items on `grid` a character can walk to, sorted."
  @spec names(Grid.t()) :: [String.t()]
  def names(%Grid{cells: cells}) do
    cells
    |> Map.values()
    |> Enum.map(& &1.item)
    |> Enum.uniq()
    |> Enum.reject(&(&1 in @unlisted))
    |> Enum.sort()
  end
end
