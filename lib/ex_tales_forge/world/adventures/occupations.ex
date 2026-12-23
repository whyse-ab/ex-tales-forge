defmodule TalesForge.World.Adventures.Occupations do
  @moduledoc """
  The occupations of one adventure and the words that name them (#1205),
  from `priv/adventures/<id>/occupations.json`, and the character-specific
  aliases of its character definitions:

      {"occupations": [{"id": "innkeep",
                        "creation_aliases": ["innkeeper"],
                        "address_aliases": ["innkeeper", "barkeep"]}]}

  `creation_aliases` are other words a player may use for the occupation in
  character creation. `address_aliases` are words that address a character of
  that occupation in speech. A character definition (`characters/*.json`,
  `npcs/*.json` and `extensions/*/npcs/*.json`) may hold an `"aliases"` list
  of titles or nicknames of that one character; its key is the definition id.

  `load/1` and `load_dir/1` raise `ArgumentError` for a missing or malformed
  file, an unknown or repeated key, or an alias that is not a non-empty
  string, so bad data fails in CI, not for a player.
  """

  alias TalesForge.World.Adventures

  defstruct adventure_id: nil, creation: %{}, address: [], characters: %{}

  @type t :: %__MODULE__{
          adventure_id: String.t() | nil,
          creation: %{String.t() => [String.t()]},
          address: [{String.t(), String.t()}],
          characters: %{String.t() => [String.t()]}
        }

  @keys ~w(id creation_aliases address_aliases)

  @doc "The occupations and character aliases of the adventure `adventure_id`."
  @spec load(String.t()) :: t()
  def load(adventure_id) when is_binary(adventure_id),
    do: %{(adventure_id |> Adventures.dir() |> load_dir()) | adventure_id: adventure_id}

  @doc "The occupations and character aliases of the adventure pack in `dir`."
  @spec load_dir(String.t()) :: t()
  def load_dir(dir) do
    path = Path.join(dir, "occupations.json")
    unless File.regular?(path), do: raise(ArgumentError, "occupations.json missing in #{path}")
    source = "#{Path.basename(dir)} occupations.json"

    raw = read!(path, source)
    unknown!(Map.keys(raw) -- ["occupations"], source)

    entries = entries!(raw["occupations"], source)

    %__MODULE__{
      creation: Map.new(entries, &{&1["id"], &1["creation_aliases"]}),
      address: for(e <- entries, name <- e["address_aliases"], do: {name, e["id"]}),
      characters: characters!(dir)
    }
  end

  defp read!(path, source) do
    case path |> File.read!() |> Jason.decode() do
      {:ok, %{} = map} -> Map.delete(map, "_doc")
      {:ok, _other} -> raise ArgumentError, "#{source}: must be a JSON object"
      {:error, error} -> raise ArgumentError, "#{source}: #{Exception.message(error)}"
    end
  end

  defp unknown!([], _source), do: :ok

  defp unknown!(extra, source),
    do: raise(ArgumentError, "#{source}: unknown keys #{inspect(extra)}")

  defp entries!(list, source) when is_list(list) and list != [] do
    entries = Enum.map(list, &entry!(&1, source))
    ids = Enum.map(entries, & &1["id"])
    repeated = ids -- Enum.uniq(ids)

    if repeated != [],
      do: raise(ArgumentError, "#{source}: repeated occupations #{inspect(repeated)}")

    entries
  end

  defp entries!(_other, source),
    do: raise(ArgumentError, "#{source}: occupations must be a non-empty list")

  defp entry!(%{"id" => id} = entry, source) when is_binary(id) and id != "" do
    unknown!(Map.keys(entry) -- @keys, "#{source}: #{id}")

    Map.new(@keys -- ["id"], fn key ->
      {key, aliases!(entry[key] || [], "#{source}: #{id} #{key}")}
    end)
    |> Map.put("id", id)
  end

  defp entry!(_other, source),
    do: raise(ArgumentError, "#{source}: each occupation needs a non-empty string id")

  defp aliases!(list, where) when is_list(list) do
    unless Enum.all?(list, &(is_binary(&1) and &1 != "")),
      do: raise(ArgumentError, "#{where}: each alias must be a non-empty string")

    Enum.map(list, &String.downcase/1)
  end

  defp aliases!(_other, where), do: raise(ArgumentError, "#{where}: must be a list")

  # The "aliases" of each character definition, by definition id.
  defp characters!(dir) do
    ["characters/*.json", "npcs/*.json", "extensions/*/npcs/*.json"]
    |> Enum.flat_map(&Path.wildcard(Path.join(dir, &1)))
    |> Enum.flat_map(&character_aliases!/1)
    |> Map.new()
  end

  defp character_aliases!(path) do
    raw = read!(path, path)

    case {raw["id"], raw["aliases"]} do
      {_id, nil} -> []
      {id, list} when is_binary(id) -> [{id, aliases!(list, "#{path}: aliases")}]
      _other -> raise ArgumentError, "#{path}: aliases needs a string id"
    end
  end
end
