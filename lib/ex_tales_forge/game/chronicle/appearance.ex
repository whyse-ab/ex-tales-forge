defmodule TalesForge.Game.Chronicle.Appearance do
  @moduledoc """
  Issue #1022 (decision 0064): what a character can see of a thing, apart
  from its internal truth (name, mood, stock counts, container contents).

  A `thing` or `place` fact can carry an `"appearance"`. A thing with no
  appearance shows its name. A place fact lists the appearances of its
  fixtures and containers in `"appearances"`, one `<name>: <appearance>`
  line each; a fixture or container with no line shows its name.

  `glance/2` is the casual look (`/look`): the room, and the people, the
  fixtures and containers, and the loose things on the ground here, each by
  appearance. It shows no moods, no counts, no open or closed state and no
  contents of containers. A hidden thing stays out of sight (decision 0060).
  Pure: nothing here writes.
  """

  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts

  @typedoc "What a glance sees: the room, and the appearances of the people, the fixtures and containers, and the ground."
  @type glance :: %{
          room: String.t(),
          people: [String.t()],
          things: [String.t()],
          ground: [String.t()]
        }

  @doc "The fact with its `\"appearance\"`, or the fact as it is when `text` is nil or empty."
  @spec put(map(), String.t() | nil) :: map()
  def put(fact, text) when text in [nil, ""], do: fact
  def put(fact, text), do: Map.put(fact, "appearance", text)

  @doc "The appearance of `name` in the `<name>: <appearance>` lines of a place, or nil."
  @spec named([String.t()] | nil, String.t()) :: String.t() | nil
  def named(lines, name) do
    Enum.find_value(List.wrap(lines), fn line ->
      case String.split(line, ":", parts: 2) do
        [^name, text] -> String.trim(text)
        _other -> nil
      end
    end)
  end

  @doc "The place fact with the appearance of `location`: its `appearance`, else its blurb."
  @spec place(map(), map()) :: map()
  def place(fact, location), do: put(fact, location["appearance"] || location["blurb"])

  @doc "What `actor` sees at a glance: the room, the people and the things here, by appearance."
  @spec glance([Facts.row()], String.t()) :: glance()
  def glance(rows, actor) do
    here = Facts.place(rows, actor)
    place = rows |> Facts.facts("place") |> Enum.find(%{"id" => here}, &(&1["id"] == here))
    seen = Facts.perceived(rows, actor)

    %{
      room:
        Enum.join(["You are in #{place["name"] || here}." | List.wrap(place["appearance"])], " "),
      people: Enum.map(seen.people, &of(rows, &1)),
      things: things(rows, place, seen.containers),
      ground: Enum.map(Facts.ground(rows, here), &of(rows, &1.id))
    }
  end

  @doc "What `actor` sees at a glance, as the narrator gets it: the things and the people, by appearance."
  @spec perceives([Facts.row()], String.t()) :: %{items: [String.t()], people: [String.t()]}
  def perceives(rows, actor) do
    seen = glance(rows, actor)
    %{items: seen.things ++ seen.ground, people: seen.people}
  end

  # The fixtures and the visible containers of `place`, by the appearances
  # of the place. A fixture that is a hidden container stays out of sight.
  defp things(rows, place, seen) do
    {shown, hidden} = containers(rows, place["id"], seen)

    (Map.get(place, "fixtures", []) ++ shown)
    |> Enum.uniq()
    |> Enum.reject(&(&1 in hidden))
    |> Enum.map(&(named(place["appearances"], &1) || &1))
  end

  # The names of the containers at `place`: the ones in `seen`, and the others.
  defp containers(rows, place, seen) do
    {shown, hidden} =
      rows
      |> Containers.ids("container")
      |> Enum.filter(&(Containers.holder(rows, &1) == place))
      |> Enum.split_with(&(&1 in seen))

    {Enum.map(shown, &Facts.name(rows, &1)), Enum.map(hidden, &Facts.name(rows, &1))}
  end

  defp of(rows, id) do
    case List.keyfind(Facts.things(rows), id, 0) do
      {_, %{"appearance" => appearance}} -> appearance
      _other -> Facts.name(rows, id)
    end
  end
end
