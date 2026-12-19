defmodule TalesForge.World.Locations.Seen do
  @moduledoc "One item a character sees, which way and how far (`TalesForge.World.Locations.Surroundings`)."

  defstruct item: nil, dir: nil, distance_m: 0, cell: nil

  @type dir :: :ahead | :right | :behind | :left
  @type t :: %__MODULE__{
          item: String.t(),
          dir: dir(),
          distance_m: non_neg_integer(),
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
  alias TalesForge.World.Locations.Sight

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

  @doc "The items the character at `pos` sees, nearest first in each direction."
  @spec of(Grid.t(), Position.t()) :: [Seen.t()]
  def of(%Grid{} = grid, %Position{} = pos) do
    grid
    |> Sight.view(pos.cell)
    |> Enum.filter(&listed?(grid, pos, &1))
    |> Enum.map(&seen(grid, pos, &1))
    |> Sight.nearest(pos)
  end

  defp listed?(grid, pos, cell),
    do: cell != pos.cell and Grid.at(grid, cell).item not in @unlisted

  @doc """
  The surroundings as prompt lines.

      iex> TalesForge.World.Locations.Surroundings.text([%TalesForge.World.Locations.Seen{item: "open hearth", dir: :ahead, distance_m: 6}])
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

  defp item_text(seen), do: "#{seen.item} #{seen.distance_m} m"

  @doc """
  A distance in whole metres below 10 m and to the nearest 5 m from 10 m up
  (#1068), so prose reads "45 m", not "44.5 m".

      iex> Enum.map([6.3, 12.4, 44.5], &TalesForge.World.Locations.Surroundings.round_m/1)
      [6, 10, 45]
  """
  @spec round_m(number()) :: non_neg_integer()
  def round_m(m) when m < 9.5, do: round(m)
  def round_m(m), do: round(m / 5) * 5

  defp seen(grid, pos, {x, y, _z} = cell) do
    {px, py, _pz} = pos.cell
    {dx, dy} = {x - px, y - py}
    distance = round_m(:math.sqrt(dx * dx + dy * dy) * grid.cell_m)

    %Seen{
      item: Grid.at(grid, cell).item,
      dir: Sight.dir(pos.facing, dx, dy),
      distance_m: distance,
      cell: cell
    }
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
