defmodule TalesForge.Game.Chronicle.Commands.Look do
  @moduledoc """
  `/look`: a casual glance at the scene (#1022, decision 0064): the room, the
  people, the fixtures and containers, and the loose things on the ground,
  each by appearance (`TalesForge.Game.Chronicle.Appearance.glance/2`). When
  the character's place has a grid and the character has a position there,
  adds one "Around you" line from `Surroundings` (#1059). It gives no
  contents of containers and no counts. Books nothing.
  """

  alias TalesForge.Game.Chronicle.Appearance
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.World

  @behaviour Grammar

  @impl true
  def grammar, do: Grammar.new("/look", "See the room, the people and the things here.", [])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, _args),
    do: run_with(rows, %TalesForge.Game.Chronicle.Command{actor: actor}, [])

  @doc "Runs `/look` with optional session world state (`world:`, `pos_key:`) for grid surroundings."
  @spec run_with([Facts.row()], TalesForge.Game.Chronicle.Command.t(), keyword()) ::
          {:ok, [], String.t()}
  def run_with(rows, %{actor: actor}, opts) do
    seen = Appearance.glance(rows, actor)

    lines =
      [seen.room] ++
        line("People here", seen.people) ++
        line("You see", seen.things) ++
        line("On the ground", seen.ground) ++
        around(rows, actor, opts)

    {:ok, [], Enum.join(lines, " ")}
  end

  defp around(rows, actor, opts) do
    here = Facts.place(rows, actor)

    with session_world when is_map(session_world) <- opts[:world],
         pos_key when is_binary(pos_key) <- opts[:pos_key],
         {grid, pos} when grid.id == here <- World.grid_position(session_world, pos_key),
         text when is_binary(text) <- World.around_line(grid, pos, child_doors(rows, here)) do
      [text]
    else
      _none -> []
    end
  end

  defp child_doors(rows, here) do
    world = Facts.world(rows)
    places = Movement.places(world)

    for child <- Movement.children(world, here),
        %{"at" => [x, y]} <- [Map.get(places, child, %{})],
        is_integer(x) and is_integer(y),
        into: %{},
        do: {{x, y, 0}, Movement.name(world, child)}
  end

  defp line(_label, []), do: []

  defp line(label, seen),
    do: ["#{label}: #{Enum.map_join(seen, "; ", &String.trim_trailing(&1, "."))}."]
end
