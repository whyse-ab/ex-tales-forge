defmodule TalesForge.World.Locations.Landing do
  @moduledoc """
  Where a character stands when it arrives on a grid that has no main door,
  or when it leaves a child place for its parent (#1059). Pure.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Position

  @doc """
  Stands on `coord` of `grid`, facing the first walkable neighbour in order
  south, east, west, north (fallback south).
  """
  @spec land(Grid.t(), Grid.coord()) :: Position.t()
  def land(%Grid{} = grid, coord) do
    facing =
      Enum.find([:s, :e, :w, :n], :s, fn dir ->
        match?(%{blocks: false}, Grid.at(grid, Position.neighbour(coord, dir)))
      end)

    %Position{grid_id: grid.id, cell: coord, facing: facing}
  end

  @doc "The first walkable cell of `grid` in reading order, or nil."
  @spec first_walkable(Grid.t()) :: Position.t() | nil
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
end

defmodule TalesForge.World.Locations.GridWalk do
  @moduledoc """
  Compass walks and walks onto child doors inside one grid (#1059). Pure.

  A compass walk goes straight on until the next cell blocks, is off the
  grid, or is a child door (it stops on the door). A walk toward words first
  tries the child doors by name, alias or "<name> door", and stands on the
  door cell; otherwise it is the plain walk of
  `TalesForge.World.Locations.Walk`.
  """

  alias TalesForge.World.Locations.Grid
  alias TalesForge.World.Locations.Move
  alias TalesForge.World.Locations.Move.Search
  alias TalesForge.World.Locations.Position
  alias TalesForge.World.Locations.Target
  alias TalesForge.World.Locations.Walk

  @order [:n, :e, :s, :w]
  @relative [:ahead, :right, :back, :left]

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
  def walk_direction(view, facing, door_coords \\ MapSet.new())

  def walk_direction({%Grid{scale: "region"} = grid, %Position{} = pos}, facing, _door_coords) do
    step_compass(grid, pos, facing)
  end

  def walk_direction({%Grid{} = grid, %Position{} = pos}, facing, door_coords) do
    case step_compass(grid, pos, facing) do
      {:blocked, item} -> {:blocked, item}
      {:ok, next} -> {:ok, continue_direction({grid, next}, facing, door_coords)}
    end
  end

  defp step_compass(grid, %Position{facing: facing} = pos, to) do
    turn =
      rem(Enum.find_index(@order, &(&1 == to)) - Enum.find_index(@order, &(&1 == facing)) + 4, 4)

    Move.step(grid, pos, Enum.at(@relative, turn))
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

  @doc """
  Where a walk from `{grid, position}` toward `words` ends, treating `doors`
  (`%{coord => %{name: name, terms: terms}}`) as child door cells to stand on.
  """
  @spec walk_to_doors({Grid.t(), Position.t()}, String.t(), map()) ::
          {:moved, Position.t()} | {:no_move, String.t()}
  def walk_to_doors({%Grid{} = grid, %Position{} = pos} = view, words, doors) do
    case resolve_door(view, words, doors) do
      {:moved, to} -> {:moved, to}
      :none -> Walk.resolve(grid, pos, words)
    end
  end

  defp resolve_door(_view, _words, doors) when map_size(doors) == 0, do: :none

  defp resolve_door({grid, pos}, words, doors) do
    with {:ok, coord} <- Target.among(door_names(doors), words),
         {:ok, to, _steps} <- approach_on(grid, pos, MapSet.new([coord])) do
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
end
