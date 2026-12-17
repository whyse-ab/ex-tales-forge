defmodule TalesForge.Game.Chronicle.Commands.Look do
  @moduledoc """
  `/look`: a casual glance at the scene (#1022, decision 0064): the room, the
  people, the fixtures and containers, and the loose things on the ground,
  each by appearance (`TalesForge.Game.Chronicle.Appearance.glance/2`). It
  gives no contents of containers and no counts. Books nothing.
  """

  alias TalesForge.Game.Chronicle.Appearance
  alias TalesForge.Game.Chronicle.Commands.Grammar

  @behaviour Grammar

  @impl true
  def grammar, do: Grammar.new("/look", "See the room, the people and the things here.", [])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, _args) do
    seen = Appearance.glance(rows, actor)

    lines =
      [seen.room] ++
        line("People here", seen.people) ++
        line("You see", seen.things) ++ line("On the ground", seen.ground)

    {:ok, [], Enum.join(lines, " ")}
  end

  defp line(_label, []), do: []

  defp line(label, seen),
    do: ["#{label}: #{Enum.map_join(seen, "; ", &String.trim_trailing(&1, "."))}."]
end
