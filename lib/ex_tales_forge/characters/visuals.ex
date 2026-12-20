defmodule TalesForge.Characters.Visuals do
  @moduledoc """
  Finds an adventure character (any character or the player character) by id or name, for the
  visual tasks (decision 0088).
  """

  require Logger

  alias TalesForge.World

  @type found :: %{adventure: String.t(), character: map(), path: String.t()}

  @doc """
  The character with the id or the name (any case) `query`, in the
  adventure `adventure` or in all adventures.
  """
  @spec find(String.t(), String.t() | nil) :: {:ok, found()} | {:error, {:not_found, String.t()}}
  def find(query, adventure \\ nil) do
    wanted = String.downcase(query)

    adventure
    |> adventures()
    |> Stream.flat_map(&characters/1)
    |> Enum.find(
      &(&1.character["id"] == query or String.downcase(&1.character["name"] || "") == wanted)
    )
    |> case do
      nil -> {:error, {:not_found, query}}
      found -> {:ok, found}
    end
  end

  defp adventures(nil) do
    root = root()

    root
    |> File.ls!()
    |> Enum.filter(&File.exists?(Path.join([root, &1, "adventure.md"])))
    |> Enum.sort()
  end

  defp adventures(id), do: [id]

  # An adventure that does not load is logged and skipped, so the other adventures stay searchable.
  defp characters(adventure) do
    adventure_characters(adventure, World.pack(adventure, []))
  rescue
    error in ArgumentError ->
      Logger.warning("Adventure #{adventure} does not load: #{Exception.message(error)}")
      []
  end

  defp adventure_characters(adventure, data) do
    dir = Path.join("priv/adventures", adventure)
    characters = Enum.map(data.npcs, &found(adventure, &1, character_path(dir, &1["id"])))
    pc = data.player_character
    characters ++ [found(adventure, pc, Path.join([dir, "characters", pc["id"] <> ".json"]))]
  end

  defp found(adventure, character, path),
    do: %{adventure: adventure, character: character, path: path}

  # The source path, for messages.
  defp character_path(dir, id) do
    md = Path.join([Path.join(root(), Path.basename(dir)), "npcs", id <> ".md"])
    Path.join([dir, "npcs", id <> if(File.exists?(md), do: ".md", else: ".json")])
  end

  defp root, do: Path.join(:code.priv_dir(:ex_tales_forge), "adventures")
end
