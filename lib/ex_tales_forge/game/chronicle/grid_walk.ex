defmodule TalesForge.Game.Chronicle.GridWalk do
  @moduledoc """
  Grid walks and grid surroundings for the chronicle commands `/go` and `/look`
  (#1059).

  `/go` with a compass direction or a spot on the grid of the current place
  walks there: it updates the stored position only, books no `move` fact and
  costs no tick. `/look` adds one "Around you" line when the character's place
  has a grid and the character has a position there.

  A child place's cell on its parent's grid is a door. The child doors of a
  place come from the place tree (`parent` + `at`).
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.TerrainEvents
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.World

  @opts_key {__MODULE__, :opts}

  @doc "The session world opts of the `/go` or `/look` that is running in this process."
  @spec opts() :: keyword()
  def opts, do: Process.get(@opts_key, [])

  @doc "Runs `fun` with `opts` as the session world opts of this process."
  @spec with_opts(keyword(), (-> result)) :: result when result: term()
  def with_opts(opts, fun) do
    before = Process.get(@opts_key)
    Process.put(@opts_key, opts)

    try do
      fun.()
    after
      if before, do: Process.put(@opts_key, before), else: Process.delete(@opts_key)
    end
  end

  @directions %{
    "north" => :n,
    "n" => :n,
    "south" => :s,
    "s" => :s,
    "east" => :e,
    "e" => :e,
    "west" => :w,
    "w" => :w
  }
  @dir_words %{n: "north", e: "east", s: "south", w: "west"}

  @doc """
  The grid context of the actor in `here`: `{grid, pos, doors}` when the
  session world in `opts` (`world:`, `pos_key:`) has the actor on the grid of
  `here`. Nil otherwise. `doors` are the child doors of `here`.
  """
  @spec context(map(), String.t() | nil, keyword()) :: {struct(), struct(), map()} | nil
  def context(world, here, opts) do
    with session_world when is_map(session_world) <- opts[:world],
         pos_key when is_binary(pos_key) <- opts[:pos_key],
         {grid, pos} when grid.id == here <- World.grid_position(session_world, pos_key) do
      {grid, pos, child_doors(world, here)}
    else
      _none -> nil
    end
  end

  @doc """
  The child doors of `from`, as `%{{x, y, 0} => %{id: id, name: name, terms: terms}}`.
  """
  @spec child_doors(map(), String.t() | nil) :: %{tuple() => map()}
  def child_doors(world, from) do
    places = Movement.places(world)

    for child <- Movement.children(world, from),
        place = Map.get(places, child, %{}),
        %{"at" => [x, y]} <- [place],
        is_integer(x) and is_integer(y),
        into: %{} do
      {{x, y, 0},
       %{id: child, name: Movement.name(world, child), terms: Movement.terms(child, place)}}
    end
  end

  @doc """
  `/go` words that named no place: a compass direction or a spot on the grid
  walks there (`{:walk, pos, reply}`). Otherwise the refusal for `other`
  (`:spot` or `:unknown`).
  """
  @spec walk({[Facts.row()], String.t() | nil}, String.t(), atom()) ::
          term()
  def walk({rows, from}, words, other) do
    opts = opts()
    ctx = context(Facts.world(rows), from, opts)
    wanted = words |> String.downcase() |> String.trim() |> strip_article()

    cond do
      direction = grid_direction(ctx, wanted) -> walk_direction(ctx, direction)
      spot = grid_spot(ctx, words) -> spot
      other == :spot -> {:refused, "you see no #{words} to go to from here"}
      true -> {:refused, "there's no #{words} you know of"}
    end
  end

  defp grid_direction(nil, _wanted), do: nil
  defp grid_direction(_ctx, wanted), do: Map.get(@directions, wanted)

  defp grid_spot(nil, _words), do: nil

  defp grid_spot({grid, pos, doors}, words) do
    case World.walk_to_doors({grid, pos}, words, doors) do
      {:moved, to} -> {:walk, to, spot_reply({grid, doors}, to, words), walk_meta(grid, pos, to)}
      {:no_move, _what} -> nil
    end
  end

  defp walk_direction({grid, pos, doors}, facing) do
    door_coords = doors |> Map.keys() |> MapSet.new()
    dir = Map.fetch!(@dir_words, facing)

    case World.walk_direction({grid, pos}, facing, door_coords) do
      {:blocked, item} -> {:refused, "the way #{dir} is blocked by #{item}"}
      {:ok, to} -> {:walk, to, direction_reply({grid, doors}, to, dir), walk_meta(grid, pos, to)}
    end
  end

  defp walk_meta(grid, from, to),
    do: TerrainEvents.walk_meta(grid, from, {to, cell_item(grid, to.cell)})

  defp direction_reply({grid, doors}, to, dir) do
    case Map.get(doors, to.cell) do
      %{name: name} -> "You walk #{dir} and stand at the #{name} door."
      nil -> "You walk #{dir} onto the #{cell_item(grid, to.cell)}."
    end
  end

  defp spot_reply({grid, doors}, to, words) do
    case Map.get(doors, to.cell) do
      %{name: name} -> "You walk to the #{name} door."
      nil -> "You walk to the #{String.trim(words)} on the #{cell_item(grid, to.cell)}."
    end
  end

  defp cell_item(grid, coord) do
    case World.cell_at(grid, coord) do
      %{item: item} -> item
      nil -> "ground"
    end
  end

  defp strip_article("the " <> rest), do: rest
  defp strip_article(words), do: words

  @doc """
  The "Around you" line for `/look` of `actor` on `rows`, as a suffix that
  starts with a space. Empty when the actor has no grid position.
  """
  @spec around([Facts.row()], String.t(), keyword()) :: String.t()
  def around(rows, actor, opts) do
    here = Facts.place(rows, actor)

    with {grid, pos, doors} <- context(Facts.world(rows), here, opts),
         text when is_binary(text) <- World.around_line(grid, pos, door_names(doors)) do
      " " <> text
    else
      _none -> ""
    end
  end

  defp door_names(doors), do: Map.new(doors, fn {coord, %{name: name}} -> {coord, name} end)
end
