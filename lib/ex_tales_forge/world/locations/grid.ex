defmodule TalesForge.World.Locations.Legend do
  @moduledoc """
  What each character of a grid means at one scale (docs/design-locations.md).

  World-pack data, one file per scale (`world/legends/<scale>.json`), so the
  same character can mean different things at different scales (`S` is
  stairs in a room, sea in a region). `aliases` are the other words a
  player may use for the item ("bar" for the bar desk). `blocks` stops walking, `opaque` stops
  sight; they are separate because a window blocks walking but not sight.
  """

  alias TalesForge.World.Locations.Legend.Item

  defstruct scale: nil, cell_m: 1, items: %{}

  @type t :: %__MODULE__{scale: String.t(), cell_m: number(), items: %{String.t() => Item.t()}}

  defmodule Item do
    @moduledoc "One legend entry: the item a character stands for."
    defstruct item: nil, blocks: false, opaque: false, link: nil, aliases: []

    @type t :: %__MODULE__{
            item: String.t(),
            blocks: boolean(),
            opaque: boolean(),
            link: %{dz: integer()} | nil,
            aliases: [String.t()]
          }

    @doc "An item from its legend entry."
    @spec new(map()) :: t()
    def new(entry) do
      %__MODULE__{
        item: entry["item"],
        blocks: entry["blocks"] == true,
        opaque: entry["opaque"] == true,
        link: link(entry["link"]),
        aliases: Map.get(entry, "aliases", [])
      }
    end

    defp link(%{"dz" => dz}) when is_integer(dz), do: %{dz: dz}
    defp link(_link), do: nil
  end

  @doc """
  A legend from its decoded JSON.

      iex> {:ok, legend} = TalesForge.World.Locations.Legend.parse(%{"scale" => "room", "items" => %{"#" => %{"item" => "wall", "blocks" => true}}})
      iex> legend.items["#"].blocks
      true
  """
  @spec parse(map()) :: {:ok, t()} | {:error, term()}
  def parse(%{"scale" => scale, "items" => %{} = items} = data) when is_binary(scale) do
    if Enum.all?(items, &entry?/1) do
      {:ok,
       %__MODULE__{
         scale: scale,
         cell_m: Map.get(data, "cell_m", 1),
         items: Map.new(items, fn {char, entry} -> {char, Item.new(entry)} end)
       }}
    else
      {:error, :bad_item}
    end
  end

  def parse(_data), do: {:error, :bad_legend}

  # One character (a single codepoint) and an item name.
  defp entry?({<<_char::utf8>>, %{"item" => item}}), do: is_binary(item)
  defp entry?(_entry), do: false
end

defmodule TalesForge.World.Locations.Cell do
  @moduledoc "One grid cell: the legend item it holds (docs/design-locations.md §3)."

  alias TalesForge.World.Locations.Legend

  defstruct item: nil, char: nil, blocks: false, opaque: false, link: nil, child: nil, aliases: []

  @type t :: %__MODULE__{
          item: String.t(),
          char: String.t(),
          blocks: boolean(),
          opaque: boolean(),
          link: %{dz: integer()} | nil,
          child: String.t() | nil,
          aliases: [String.t()]
        }

  @doc "The cell for `char` in `legend`."
  @spec new(String.t(), Legend.t()) :: t()
  def new(char, %Legend{} = legend) do
    entry = Map.fetch!(legend.items, char)

    %__MODULE__{
      item: entry.item,
      char: char,
      blocks: entry.blocks,
      opaque: entry.opaque,
      link: entry.link,
      aliases: entry.aliases
    }
  end
end

defmodule TalesForge.World.Locations.Grid do
  @moduledoc """
  One 20×20 grid at one level `z` (docs/design-locations.md §2–3).

  Parsed from an ASCII block, one character per cell, read through the
  scale's `TalesForge.World.Locations.Legend`. Row 0 is north; `y` grows south.
  """

  alias TalesForge.World.Locations.Cell
  alias TalesForge.World.Locations.Legend

  @size 20

  defstruct id: nil, scale: nil, cell_m: 1, z: 0, cells: %{}

  @type coord :: {integer(), integer(), integer()}
  @type t :: %__MODULE__{
          id: String.t(),
          scale: String.t(),
          cell_m: number(),
          z: integer(),
          cells: %{coord() => Cell.t()}
        }

  @doc "The grid side, in cells."
  @spec size() :: pos_integer()
  def size, do: @size

  @doc """
  A grid from its ASCII block. `meta` has the grid's `:id` and `:z`.

      iex> {:ok, legend} = TalesForge.World.Locations.Legend.parse(%{"scale" => "room", "items" => %{"." => %{"item" => "floor"}}})
      iex> ascii = String.duplicate(String.duplicate(".", 20) <> "\\n", 20)
      iex> {:ok, grid} = TalesForge.World.Locations.Grid.parse(ascii, legend, %{id: "yard", z: 0})
      iex> TalesForge.World.Locations.Grid.at(grid, {0, 0, 0}).item
      "floor"
  """
  @spec parse(String.t(), Legend.t(), %{id: String.t(), z: integer()}) ::
          {:ok, t()} | {:error, term()}
  def parse(ascii, %Legend{} = legend, meta) do
    rows = ascii |> String.split("\n") |> Enum.reject(&(&1 == ""))

    with :ok <- check_size(rows),
         {:ok, cells} <- cells(rows, legend, meta.z) do
      {:ok,
       %__MODULE__{
         id: meta.id,
         scale: legend.scale,
         cell_m: legend.cell_m,
         z: meta.z,
         cells: cells
       }}
    end
  end

  @doc "The cell at `coord`, or nil off the grid."
  @spec at(t(), coord()) :: Cell.t() | nil
  def at(%__MODULE__{} = grid, coord), do: Map.get(grid.cells, coord)

  @doc "The cells holding `item`, in reading order."
  @spec find(t(), String.t()) :: [coord()]
  def find(%__MODULE__{} = grid, item) do
    grid.cells
    |> Enum.filter(fn {_coord, cell} -> cell.item == item end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort_by(fn {x, y, z} -> {z, y, x} end)
  end

  defp check_size(rows) do
    if length(rows) == @size and Enum.all?(rows, &(String.length(&1) == @size)),
      do: :ok,
      else: {:error, :not_20x20}
  end

  defp cells(rows, legend, z) do
    coded = rows |> Enum.with_index() |> Enum.flat_map(&row(&1, z))

    case Enum.find(coded, &unknown?(&1, legend)) do
      nil -> {:ok, Map.new(coded, &cell(&1, legend))}
      {{x, y, _z}, char} -> {:error, {:unknown_char, char, {x, y}}}
    end
  end

  defp row({line, y}, z) do
    line
    |> String.graphemes()
    |> Enum.with_index()
    |> Enum.map(fn {char, x} -> {{x, y, z}, char} end)
  end

  defp unknown?({_coord, char}, legend), do: not Map.has_key?(legend.items, char)
  defp cell({coord, char}, legend), do: {coord, Cell.new(char, legend)}
end

defmodule TalesForge.World.Locations.Position do
  @moduledoc """
  Where a character stands in a grid and which way it faces
  (docs/design-locations.md §5). Compass facing; row 0 is north.
  """

  alias TalesForge.World.Locations.Grid

  defstruct grid_id: nil, cell: nil, facing: :s

  @type facing :: :n | :e | :s | :w
  @type t :: %__MODULE__{grid_id: String.t(), cell: Grid.coord(), facing: facing()}

  @start_char "D"
  @offsets %{n: {0, -1}, e: {1, 0}, s: {0, 1}, w: {-1, 0}}

  @doc """
  The start position: on the main door (`D`), facing into the grid, away
  from the edge the door is on. Nil when the grid has no `D`.
  """
  @spec start(Grid.t()) :: t() | nil
  def start(%Grid{} = grid) do
    case Enum.find(Enum.sort(grid.cells), fn {_coord, cell} -> cell.char == @start_char end) do
      {coord, _cell} -> %__MODULE__{grid_id: grid.id, cell: coord, facing: inward(coord)}
      nil -> nil
    end
  end

  @doc "The neighbour of `coord` one cell toward `facing`."
  @spec neighbour(Grid.coord(), facing()) :: Grid.coord()
  def neighbour({x, y, z}, facing) do
    {dx, dy} = Map.fetch!(@offsets, facing)
    {x + dx, y + dy, z}
  end

  @doc "The four compass directions, in a fixed order."
  @spec compass() :: [facing()]
  def compass, do: [:n, :e, :s, :w]

  @doc """
  Stands on `coord` of `grid`, facing the first walkable neighbour in order
  south, east, west, north (fallback south).
  """
  @spec land(Grid.t(), Grid.coord()) :: t()
  def land(%Grid{} = grid, coord) do
    facing =
      Enum.find([:s, :e, :w, :n], :s, fn dir ->
        match?(%{blocks: false}, Grid.at(grid, neighbour(coord, dir)))
      end)

    %__MODULE__{grid_id: grid.id, cell: coord, facing: facing}
  end

  @doc "The first walkable cell of `grid` in reading order, or nil."
  @spec first_walkable(Grid.t()) :: t() | nil
  def first_walkable(%Grid{cells: cells} = grid) do
    cells
    |> Enum.filter(fn {_coord, cell} -> not cell.blocks end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort_by(fn {x, y, z} -> {z, y, x} end)
    |> case do
      [coord | _] -> land(grid, coord)
      [] -> nil
    end
  end

  defp inward({_x, 0, _z}), do: :s
  defp inward({_x, 19, _z}), do: :n
  defp inward({0, _y, _z}), do: :e
  defp inward({_x, _y, _z}), do: :w
end
