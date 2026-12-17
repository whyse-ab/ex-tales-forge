defmodule TalesForge.Game.Chronicle.Commands.Look do
  @moduledoc """
  `/look`: a casual glance at the scene (#1022, decision 0064). It gives the
  room and its appearance, the people here by appearance, the fixtures and
  containers here by appearance, and the loose things on the ground by
  appearance. It gives no moods, no counts, no open or closed state and no
  contents of containers. A hidden thing stays out of
  sight (decision 0060). Books nothing.

  The appearance of a thing is its `"appearance"` on the chronicle, else its
  name. A fixture that is not a thing gets its appearance from the
  `"appearances"` of its place, else its name.
  """

  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts

  @behaviour Grammar

  @typedoc """
  What a glance sees: the room, and the appearances of the people, of the
  fixtures and containers, and of the loose things on the ground.
  """
  @type glance :: %{
          room: String.t(),
          people: [String.t()],
          things: [String.t()],
          ground: [String.t()]
        }

  @impl true
  def grammar, do: Grammar.new("/look", "See the room, the people and the things here.", [])

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, _args) do
    seen = glance(rows, actor)

    lines =
      [seen.room] ++
        line("People here", seen.people) ++
        line("You see", seen.things) ++ line("On the ground", seen.ground)

    {:ok, [], Enum.join(lines, " ")}
  end

  @doc "What `actor` sees at a glance: the room, the people and the things here, by appearance."
  @spec glance([Facts.row()], String.t()) :: glance()
  def glance(rows, actor) do
    here = Facts.place(rows, actor)
    place = rows |> Facts.facts("place") |> Enum.find(%{}, &(&1["id"] == here))
    seen = Facts.perceived(rows, actor)
    here? = &(Containers.holder(rows, &1) == here)
    containers = Enum.filter(seen.containers, here?)

    # A fixture that is a container here is shown as the container, or not at all when it is hidden.
    names = for id <- Containers.ids(rows, "container"), here?.(id), do: Facts.name(rows, id)
    fixtures = Enum.reject(Map.get(place, "fixtures", []), &(&1 in names))
    appearances = Map.get(place, "appearances", %{})

    %{
      room: room(place, here),
      people: Enum.map(seen.people, &appearance(rows, &1)),
      things:
        Enum.map(fixtures, &Map.get(appearances, &1, &1)) ++
          Enum.map(containers, &appearance(rows, &1)),
      ground: Enum.map(Facts.ground(rows, here), &appearance(rows, &1.id))
    }
  end

  defp room(place, here) do
    name = Map.get(place, "name", here)
    Enum.join(["You are in #{name}." | List.wrap(place["appearance"])], " ")
  end

  defp appearance(rows, id) do
    case List.keyfind(Facts.things(rows), id, 0) do
      {_, %{"appearance" => appearance}} -> appearance
      _other -> Facts.name(rows, id)
    end
  end

  defp line(_label, []), do: []

  defp line(label, seen),
    do: ["#{label}: #{Enum.map_join(seen, "; ", &String.trim_trailing(&1, "."))}."]
end
