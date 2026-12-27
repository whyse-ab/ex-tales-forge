defmodule TalesForge.Game.Chronicle.Appearance do
  @moduledoc """
  Issue #1022 (decision 0064): what a character can see of a thing, apart
  from its internal truth (name, mood, stock counts, container contents).

  A `thing` or `place` fact can carry an `"appearance"`. A thing with no
  appearance shows its name. The fixtures and containers of a place get
  their appearance at start from the `appearances` lines of the place, one
  `<name>: <appearance>` line each (`Start.Rooms`).

  `glance/2` is the casual look (`/look`): the room, and the people, the
  fixtures and containers, and the loose things on the ground here, each by
  appearance. It shows no moods, no counts, no open or closed state and no
  contents of containers. A hidden thing stays out of sight (decision 0060).
  A person shows a name only to a viewer that knows it
  (`TalesForge.Game.Chronicle.Names`, #1023). Pure: nothing here writes.
  """

  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names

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

  @cue_re ~r/^\s*((?:[^.\s]+\s+){2,}?[^,.]*|[^.]+)/

  @doc """
  The fallback short cue of an appearance when no explicit `cue:` is set (#1104, #1137).
  Keeps comma-separated parts of the first sentence until at least 3 words are reached.

      iex> TalesForge.Game.Chronicle.Appearance.cue("A stout woman behind the bar, rolled sleeves.")
      "A stout woman behind the bar"

      iex> TalesForge.Game.Chronicle.Appearance.cue("A straight-backed, forceful woman in her sixties, grey shawl.")
      "A straight-backed, forceful woman in her sixties"
  """
  @spec cue(String.t()) :: String.t()
  def cue(text) when is_binary(text) do
    (Regex.run(@cue_re, text) || [text]) |> List.last() |> String.trim()
  end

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
      people: Enum.map(seen.people, &Names.shown(rows, actor, &1)),
      things: things(rows, here, seen.containers),
      ground: for(s <- Facts.ground(rows, here), s.id in seen.items, do: of(rows, s.id))
    }
  end

  @doc "What `actor` sees at a glance, as the narrator gets it: the things and the people, by appearance."
  @spec perceives([Facts.row()], String.t()) :: %{items: [String.t()], people: [String.t()]}
  def perceives(rows, actor) do
    seen = glance(rows, actor)
    %{items: seen.things ++ seen.ground, people: seen.people}
  end

  # The fixtures and the visible containers at the place `here`, each by the
  # appearance on its `thing` fact. A hidden container stays out of sight.
  defp things(rows, here, seen) do
    rows
    |> Facts.things()
    |> Enum.filter(fn {id, thing} ->
      Containers.holder(rows, id) == here and
        (thing["kind"] == "fixture" or (thing["kind"] == "container" and id in seen))
    end)
    |> Enum.sort_by(fn {_id, thing} -> thing["kind"] != "fixture" end)
    |> Enum.map(fn {id, _thing} -> of(rows, id) end)
  end

  defp of(rows, id), do: Names.appearance(rows, id) || Facts.name(rows, id)
end
