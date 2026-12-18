defmodule TalesForge.Game.Chronicle.Commands.Go do
  @moduledoc """
  `/go <place>` (alias `/walk`, #947): the actor moves to a place, or walks on
  the grid of its current place (#1059).

  The places of the world are `place` facts on the chronicle
  (`TalesForge.Game.Chronicle.Start.Places.facts/1`). The actor's place is its
  latest `at` fact. A move to a named place books a `move` fact and an `at`
  fact, and costs the travel ticks of the route (at least 1). A grid walk
  (direction or spot on the current place's grid) updates the stored position
  only, books no `move` fact and costs no tick. A refusal books one
  `chronicle.refusal` and uses no tick. Players and NPCs use the same checks.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Rules.Travel
  alias TalesForge.World

  @behaviour Grammar

  @out ~w(out outside leave)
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

  @impl true
  def grammar,
    do:
      Map.put(
        Grammar.new("/go", "Go to a place.", [Grammar.arg(:place, :place)]),
        :aliases,
        ["/walk"]
      )

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, command), do: run_with(rows, %{command | actor: actor}, [])

  @doc "Runs `/go` with optional session world state (`world:`, `pos_key:`) for grid walks."
  @spec run_with([Facts.row()], Command.t(), keyword()) :: term()
  def run_with(rows, %Command{actor: actor, where: words}, opts) do
    world = Facts.world(rows)
    from = Facts.place(rows, actor)
    grid_ctx = grid_context(world, from, opts)

    case target({world, grid_ctx}, from, words) do
      {:ok, ^from} -> {:refused, "you are already at #{Movement.name(world, from)}"}
      {:ok, to} -> route(world, actor, {from, to})
      {:direction, facing} -> walk_direction(grid_ctx, facing)
      {:walk_spot, to} -> walk_spot(grid_ctx, to, words)
      :spot -> {:refused, "you see no #{words} to go to from here"}
      :unknown -> {:refused, "there's no #{words} you know of"}
    end
  end

  defp route(world, actor, {from, to}) do
    case Movement.route(world, from, to) do
      {:ok, stop} ->
        ticks = Travel.ticks(world, from, stop) || 1

        move = %{
          "fact" => "move",
          "who" => actor,
          "from" => from,
          "to" => stop,
          "ticks" => ticks
        }

        {:ok, [move, %{"fact" => "at", "thing" => actor, "place" => stop}],
         "You go to #{Movement.name(world, stop)}.", ticks}

      :error ->
        {:refused, "there is no way to #{Movement.name(world, to)} from here"}
    end
  end

  defp walk_direction({grid, pos, doors}, facing) do
    door_coords = doors |> Map.keys() |> MapSet.new()
    dir = Map.fetch!(@dir_words, facing)

    case World.walk_direction({grid, pos}, facing, door_coords) do
      {:blocked, item} -> {:refused, "the way #{dir} is blocked by #{item}"}
      {:ok, to} -> {:walk, to, direction_reply({grid, doors}, to, dir)}
    end
  end

  defp walk_spot({grid, _pos, doors}, to, words),
    do: {:walk, to, spot_reply({grid, doors}, to, words)}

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

  # The place or grid target the words name: the way out, a place by id, name
  # or alias, a compass direction on the current grid, a spot on the current
  # grid, a non-grid room fixture, or nothing known.
  defp target({world, grid_ctx}, from, words) do
    places = Movement.places(world)
    wanted = words |> String.downcase() |> String.trim() |> strip_article()

    named =
      Enum.find(Enum.sort(Map.keys(places)), fn id ->
        wanted in Movement.terms(id, Map.get(places, id, %{}))
      end)

    cond do
      wanted in @out -> way_out(world, from)
      named != nil -> {:ok, named}
      direction = grid_direction(grid_ctx, wanted) -> direction
      spot = grid_spot(grid_ctx, words) -> spot
      spot?(places, from, wanted) -> :spot
      true -> :unknown
    end
  end

  defp grid_direction(nil, _wanted), do: nil

  defp grid_direction(_grid_ctx, wanted) do
    case Map.get(@directions, wanted) do
      nil -> nil
      facing -> {:direction, facing}
    end
  end

  defp grid_spot(nil, _words), do: nil

  defp grid_spot({grid, pos, doors}, words) do
    case World.walk_to_doors({grid, pos}, words, doors) do
      {:moved, to} -> {:walk_spot, to}
      {:no_move, _what} -> nil
    end
  end

  defp grid_context(world, from, opts) do
    with session_world when is_map(session_world) <- opts[:world],
         pos_key when is_binary(pos_key) <- opts[:pos_key],
         {grid, pos} when grid.id == from <- World.grid_position(session_world, pos_key) do
      {grid, pos, child_doors(world, from)}
    else
      _none -> nil
    end
  end

  defp child_doors(world, from) do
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

  defp way_out(world, from) do
    case World.way_out(world, from, "out") do
      nil -> :unknown
      place -> {:ok, place}
    end
  end

  # A spot of the room: a fixture of the place, or a word of one.
  defp spot?(places, from, wanted) do
    places
    |> Map.get(from, %{})
    |> Map.get("fixtures", [])
    |> Enum.any?(fn fixture ->
      fixture = String.downcase(fixture)
      wanted == fixture or wanted in String.split(fixture)
    end)
  end

  defp strip_article("the " <> rest), do: rest
  defp strip_article(words), do: words
end
