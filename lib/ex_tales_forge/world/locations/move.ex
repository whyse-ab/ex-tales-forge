defmodule TalesForge.World.Locations.Move.Search do
  @moduledoc """
  The state of `TalesForge.World.Locations.Move.approach/3`'s breadth-first
  search: the cells still to visit, the cells seen and the next layer.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Position

  defstruct grid: nil, targets: MapSet.new(), queue: [], seen: MapSet.new(), next: []

  @type t :: %__MODULE__{}

  @doc "Lines up the free, unseen neighbours of `cell`, `steps` away, and marks them seen."
  @spec expand(t(), Grid.coord(), [Position.facing()]) :: t()
  def expand(%__MODULE__{} = search, cell, steps) do
    found =
      Enum.filter(
        Enum.map(Position.compass(), &{Position.neighbour(cell, &1), &1}),
        &open?(search, &1)
      )

    seen = Enum.reduce(found, search.seen, fn {to, _facing}, acc -> MapSet.put(acc, to) end)
    %__MODULE__{search | seen: seen, next: Enum.map(found, fn {to, f} -> {to, steps ++ [f]} end)}
  end

  @doc "Appends the lined-up layer to the queue."
  @spec push(t()) :: t()
  def push(%__MODULE__{} = search),
    do: %__MODULE__{search | queue: search.queue ++ search.next, next: []}

  defp open?(search, {to, _facing}),
    do: not MapSet.member?(search.seen, to) and free?(Grid.at(search.grid, to))

  defp free?(%{blocks: false}), do: true
  defp free?(_cell), do: false
end

defmodule TalesForge.World.Locations.Move do
  @moduledoc """
  Neighbour steps inside one grid (docs/design-locations.md §5). Pure.

  A step goes one cell ahead, back, left or right of the facing (or in a
  compass direction) and turns the character that way. Cells whose legend item
  `blocks` (walls, tables, the hearth) can't be entered; chairs, doors and
  stairs can.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Move.Search
  alias TalesForge.World.Locations.Position

  @type dir :: :ahead | :back | :left | :right

  @turns %{ahead: 0, right: 1, back: 2, left: 3}

  @doc ~s[One step toward `dir`; `{:blocked, item}` into a blocking cell or off the grid (`"edge"`).]
  @spec step(Grid.t(), Position.t(), dir()) :: {:ok, Position.t()} | {:blocked, String.t()}
  def step(%Grid{} = grid, %Position{} = pos, dir) do
    facing = rotate(pos.facing, Map.fetch!(@turns, dir))
    step_compass(grid, pos, facing)
  end

  @doc "One step in compass direction `facing`; sets `facing` and updates `cell`."
  @spec step_compass(Grid.t(), Position.t(), Position.facing()) ::
          {:ok, Position.t()} | {:blocked, String.t()}
  def step_compass(%Grid{} = grid, %Position{} = pos, facing) do
    to = Position.neighbour(pos.cell, facing)

    case Grid.at(grid, to) do
      nil -> {:blocked, "edge"}
      %{blocks: true} = cell -> {:blocked, cell.item}
      _cell -> {:ok, %Position{pos | cell: to, facing: facing}}
    end
  end

  @doc """
  Walks in compass direction `facing` until the next cell blocks, is off the
  grid, or is in `door_coords` (stops on a child door). A blocked first step
  returns `{:blocked, item}`.
  """
  @spec walk_direction(
          {Grid.t(), Position.t()},
          Position.facing(),
          MapSet.t(Grid.coord())
        ) :: {:ok, Position.t()} | {:blocked, String.t()}
  def walk_direction({%Grid{} = grid, %Position{} = pos}, facing, door_coords \\ MapSet.new()) do
    case step_compass(grid, pos, facing) do
      {:blocked, item} -> {:blocked, item}
      {:ok, next} -> {:ok, continue_direction({grid, next}, facing, door_coords)}
    end
  end

  defp continue_direction({grid, pos}, facing, door_coords) do
    if MapSet.member?(door_coords, pos.cell) do
      pos
    else
      case step_compass(grid, pos, facing) do
        {:ok, next} -> continue_direction({grid, next}, facing, door_coords)
        {:blocked, _item} -> pos
      end
    end
  end

  @doc "Turns in place."
  @spec turn(Position.t(), :left | :right | :around) :: Position.t()
  def turn(%Position{} = pos, :left), do: %Position{pos | facing: rotate(pos.facing, 3)}
  def turn(%Position{} = pos, :right), do: %Position{pos | facing: rotate(pos.facing, 1)}
  def turn(%Position{} = pos, :around), do: %Position{pos | facing: rotate(pos.facing, 2)}

  @doc """
  Walks the shortest way to the nearest free cell next to `item` and faces
  it. Returns the end position and the compass steps taken, or
  `:unreachable`.
  """
  @spec approach(Grid.t(), Position.t(), String.t()) ::
          {:ok, Position.t(), [Position.facing()]} | :unreachable
  def approach(%Grid{} = grid, %Position{} = pos, item) do
    targets = MapSet.new(Grid.find(grid, item))

    search = %Search{
      grid: grid,
      targets: targets,
      queue: [{pos.cell, []}],
      seen: MapSet.new([pos.cell])
    }

    case search(search) do
      {cell, steps, facing} -> {:ok, %Position{pos | cell: cell, facing: facing}, steps}
      nil -> :unreachable
    end
  end

  @doc """
  Walks the shortest way onto one of `targets` (walkable cells such as child
  doors). Returns the end position and the compass steps taken, or
  `:unreachable`.
  """
  @spec approach_on(Grid.t(), Position.t(), MapSet.t(Grid.coord())) ::
          {:ok, Position.t(), [Position.facing()]} | :unreachable
  def approach_on(%Grid{} = grid, %Position{} = pos, targets) do
    search = %Search{
      grid: grid,
      targets: targets,
      queue: [{pos.cell, []}],
      seen: MapSet.new([pos.cell])
    }

    case search_on(search) do
      {cell, []} -> {:ok, %Position{pos | cell: cell}, []}
      {cell, steps} -> {:ok, %Position{pos | cell: cell, facing: List.last(steps)}, steps}
      nil -> :unreachable
    end
  end

  # Breadth-first over free cells; the first cell with a target next to it wins.
  defp search(%Search{queue: []}), do: nil

  defp search(%Search{queue: [{cell, steps} | queue]} = search) do
    case Enum.find(Position.compass(), &(Position.neighbour(cell, &1) in search.targets)) do
      nil ->
        search
        |> Search.expand(cell, steps)
        |> Map.put(:queue, queue)
        |> Search.push()
        |> search()

      facing ->
        {cell, steps, facing}
    end
  end

  # Breadth-first over free cells; the first cell in `targets` wins.
  defp search_on(%Search{queue: []}), do: nil

  defp search_on(%Search{queue: [{cell, steps} | queue]} = search) do
    if MapSet.member?(search.targets, cell) do
      {cell, steps}
    else
      search
      |> Search.expand(cell, steps)
      |> Map.put(:queue, queue)
      |> Search.push()
      |> search_on()
    end
  end

  defp rotate(facing, quarter_turns) do
    compass = Position.compass()
    index = Enum.find_index(compass, &(&1 == facing))
    Enum.at(compass, rem(index + quarter_turns, 4))
  end
end

defmodule TalesForge.World.Locations.Walk do
  @moduledoc """
  A walk inside one grid (docs/design-locations.md, step 2). Pure.

  The target words resolve to a child door (standing on the door cell) or an
  item on the grid (`TalesForge.World.Locations.Target`, the legend aliases);
  the character walks the shortest way to it (`Move.approach_on/3` or
  `Move.approach/3`). Words for nothing on the grid, or an item it cannot
  reach, move nothing.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Move
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Target

  @lead_in ~r/\b(?:over to|up to|across to|back to|to|toward|towards|into|by|near)\s+(.+)$/iu
  @articles ~r/^(?:the|a|an|that|this|my)\s+/iu

  @doc "Where a walk toward `words` ends: `{:moved, pos}`, or `{:no_move, words}`."
  @spec resolve(Grid.t(), Position.t(), String.t()) ::
          {:moved, Position.t()} | {:no_move, String.t()}
  def resolve(%Grid{} = grid, %Position{} = pos, words),
    do: resolve_with_doors({grid, pos}, words, %{})

  @doc "Where a walk toward `words` ends, treating `doors` as child door cells to stand on."
  @spec resolve_with_doors({Grid.t(), Position.t()}, String.t(), map()) ::
          {:moved, Position.t()} | {:no_move, String.t()}
  def resolve_with_doors({%Grid{} = grid, %Position{} = pos}, words, doors) do
    case resolve_door({grid, pos}, words, doors) do
      {:moved, to} ->
        {:moved, to}

      :none ->
        with {:ok, item} <- Target.resolve(grid, words),
             {:ok, to, _steps} <- Move.approach(grid, pos, item) do
          {:moved, to}
        else
          _none -> {:no_move, phrase(words)}
        end
    end
  end

  defp resolve_door(_view, _words, doors) when map_size(doors) == 0, do: :none

  defp resolve_door({grid, pos}, words, doors) do
    names = door_names(doors)

    with {:ok, coord} <- Target.among(names, words),
         {:ok, to, _steps} <- Move.approach_on(grid, pos, MapSet.new([coord])) do
      {:moved, to}
    else
      _none -> :none
    end
  end

  defp door_names(doors) do
    for {coord, %{name: name, terms: terms}} <- doors,
        raw <- [name | terms],
        term <- [raw, raw <> " door"],
        norm = normalize(term),
        norm != "",
        into: %{},
        do: {norm, coord}
  end

  defp normalize(words) do
    words
    |> String.downcase()
    |> String.replace(~r/[^\p{L}\p{N}]+/u, " ")
    |> String.split()
    |> Enum.reject(&(&1 in ~w(the a an that this my his her its their)))
    |> Enum.join(" ")
  end

  @doc """
  The words of `text` that name where the character goes, for the note
  when there is no such thing here.

      iex> TalesForge.World.Locations.Walk.phrase("I walk over to the dragon.")
      "dragon"
      iex> TalesForge.World.Locations.Walk.phrase("dragon")
      "dragon"
  """
  @spec phrase(String.t()) :: String.t()
  def phrase(text) do
    words =
      case Regex.run(@lead_in, text, capture: :all_but_first) do
        [rest] -> rest
        nil -> text
      end

    words |> String.trim() |> String.trim_trailing(".") |> String.replace(@articles, "")
  end
end
