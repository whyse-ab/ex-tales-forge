defmodule TalesForge.Game.Chronicle.Commands.Look do
  @moduledoc """
  `/look`: the room, the people here, the things on the ground, each
  container here with open, closed, or closed and locked (#980), and the
  contents of open containers (#990). Books nothing.
  """

  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts

  @behaviour Grammar

  @impl true
  def grammar, do: Grammar.new("/look", "See the room, the people and the things here.", [])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, _args) do
    here = Facts.place(rows, actor)
    seen = Facts.perceived(rows, actor)
    containers = Enum.filter(seen.containers, &(Containers.holder(rows, &1) == here))

    lines =
      [room(rows, here)] ++
        line("People here", Enum.map(seen.people, &Facts.name(rows, &1))) ++
        line("On the ground", Enum.map(Facts.ground(rows, here), &shown/1)) ++
        Enum.flat_map(containers, &container_lines(rows, &1))

    {:ok, [], Enum.join(lines, " ")}
  end

  defp room(rows, place) do
    name =
      rows
      |> Facts.facts("place")
      |> Enum.find(%{}, &(&1["id"] == place))
      |> Map.get("name", place)

    "You are in #{name}."
  end

  defp line(_label, []), do: []
  defp line(label, names), do: ["#{label}: #{Enum.join(names, ", ")}."]

  defp container_lines(rows, container) do
    name = Facts.name(rows, container)

    if Containers.open?(rows, container) do
      ["The #{name} is open."] ++
        line("On the #{name}", Enum.map(Containers.contents(rows, container), &shown/1))
    else
      ["The #{name} is closed#{if Containers.locked?(rows, container), do: " and locked"}."]
    end
  end

  defp shown(%{name: name, quantity: 1}), do: name
  defp shown(%{name: name, quantity: q}), do: "#{q} #{name}"
end
