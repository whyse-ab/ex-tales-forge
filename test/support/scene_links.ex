defmodule TalesForge.SceneLinks do
  @moduledoc """
  Issue #1001: the scene link check. Each `[[Name]]` in a scene file
  (`docs/adventures/**/scenes/*.md`) must name an entity of the pack: a
  place, a container that a place authors, an NPC or a catalogue item, by
  its name, id or alias. A link in backticks is an example and is skipped.

  The pack is read through `TalesForge.World.Pack`, and the containers
  through `TalesForge.Game.Chronicle.Start.Rooms`, so there is no second
  parser.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Start.Rooms
  alias TalesForge.World.Pack

  @doc "The scene files of all adventures."
  @spec scene_files() :: [Path.t()]
  def scene_files, do: Path.wildcard("docs/adventures/**/scenes/*.md")

  @doc """
  The names that a link can use for the pack `adventure_id` with all its
  extensions: names, ids and aliases, in lower case.
  """
  @spec names(String.t()) :: MapSet.t(String.t())
  def names(adventure_id) do
    pack = Pack.load(adventure_id, TalesForge.World.Features.normalize(features()))

    places =
      for {id, place} <- pack.locations, do: Map.merge(place, %{"fact" => "place", "id" => id})

    containers = for %{"kind" => "container"} = thing <- Rooms.facts(places), do: thing

    (places ++ containers ++ pack.npcs ++ Characters.item_catalogue())
    |> Enum.flat_map(&[&1["id"], &1["name"] | List.wrap(&1["aliases"])])
    |> Enum.reject(&is_nil/1)
    |> MapSet.new(&normalize/1)
  end

  @doc """
  The broken links of the file at `path`, as `"<path>:<line>: [[<name>]]"`.
  `names` is the set from `names/1`.
  """
  @spec broken(Path.t(), MapSet.t(String.t())) :: [String.t()]
  def broken(path, names) do
    for {line, n} <- path |> File.read!() |> String.split("\n") |> Enum.with_index(1),
        [_, name] <- Regex.scan(~r/\[\[([^\]]+)\]\]/, without_code(line)),
        not MapSet.member?(names, normalize(name)),
        do: "#{path}:#{n}: [[#{name}]]"
  end

  defp features, do: ~w(inn_world antagonist hierarchical_locations)

  defp without_code(line), do: String.replace(line, ~r/`[^`]*`/, "")

  defp normalize(name), do: name |> String.trim() |> String.downcase()
end
