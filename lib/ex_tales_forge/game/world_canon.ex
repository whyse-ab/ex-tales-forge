defmodule TalesForge.Game.WorldCanon do
  @moduledoc """
  What a player may be in one adventure: the peoples, classes and origins
  (past occupations) its world allows, from `priv/adventures/<id>/canon.json`.

      {"peoples": [{"id": "human", "label": "Human", "blurb": "..."}],
       "classes": [...], "origins": [...]}

  An `id` is a label of the character rules (`TalesForge.CharacterCreation.rules/1`):
  a race, a class, and an origin from the rules' occupation choices. A blurb is
  player-facing, with no game numbers. `load/1` raises `ArgumentError` for a
  missing or malformed file, an unknown or repeated id, or an empty list; the
  test that loads every pack makes that fail in CI, not for a player.
  """

  alias TalesForge.CharacterCreation
  alias TalesForge.Game.Adventures
  alias TalesForge.Game.WorldCanon.Entry

  @kinds ~w(peoples classes origins)

  defstruct adventure_id: nil, peoples: [], classes: [], origins: []

  @type t :: %__MODULE__{
          adventure_id: String.t(),
          peoples: [Entry.t()],
          classes: [Entry.t()],
          origins: [Entry.t()]
        }

  @doc "The canon of an adventure, checked against its character rules."
  @spec load(String.t()) :: t()
  def load(adventure_id) when is_binary(adventure_id) do
    path = adventure_id |> Adventures.dir() |> Path.join("canon.json")

    unless File.regular?(path), do: raise(ArgumentError, "canon.json missing in #{path}")

    raw = path |> File.read!() |> Jason.decode!() |> Map.delete("_doc")
    source = "#{adventure_id} canon.json"

    case Map.keys(raw) -- @kinds do
      [] -> :ok
      extra -> raise ArgumentError, "#{source}: unknown keys #{inspect(extra)}"
    end

    rules = CharacterCreation.rules(adventure_id)

    %__MODULE__{
      adventure_id: adventure_id,
      peoples: entries!(raw["peoples"], {"peoples", allowed("peoples", rules)}, source),
      classes: entries!(raw["classes"], {"classes", allowed("classes", rules)}, source),
      origins: entries!(raw["origins"], {"origins", allowed("origins", rules)}, source)
    }
  end

  # The ids the character rules know for each kind of canon entry.
  defp allowed("peoples", %{"labels" => labels}), do: Map.keys(labels["races"])
  defp allowed("classes", %{"labels" => labels}), do: Map.keys(labels["classes"])
  defp allowed("origins", %{"creation" => creation}), do: creation["occupation"]["choices"]

  defp entries!(list, {kind, allowed_ids}, source) when is_list(list) and list != [] do
    entries = Enum.map(list, &Entry.new!(&1, "#{source} #{kind}"))
    ids = Enum.map(entries, & &1.id)

    case {ids -- Enum.uniq(ids), ids -- allowed_ids} do
      {[], []} -> entries
      {[], unknown} -> raise ArgumentError, "#{source}: unknown #{kind} #{inspect(unknown)}"
      {repeated, _} -> raise ArgumentError, "#{source}: repeated #{kind} #{inspect(repeated)}"
    end
  end

  defp entries!(_other, {kind, _allowed_ids}, source),
    do: raise(ArgumentError, "#{source}: #{kind} must be a non-empty list")
end

defmodule TalesForge.Game.WorldCanon.Entry do
  @moduledoc "One people, class or origin in a `TalesForge.Game.WorldCanon`."

  @enforce_keys [:id, :label, :blurb]
  defstruct [:id, :label, :blurb]

  @type t :: %__MODULE__{id: String.t(), label: String.t(), blurb: String.t()}

  @doc "Builds an entry from a decoded JSON map; raises `ArgumentError` naming `where`."
  @spec new!(term(), String.t()) :: t()
  def new!(%{"id" => id, "label" => label, "blurb" => blurb}, _where)
      when is_binary(id) and id != "" and is_binary(label) and label != "" and is_binary(blurb),
      do: %__MODULE__{id: id, label: label, blurb: blurb}

  def new!(other, where),
    do:
      raise(ArgumentError, "#{where}: an entry needs id, label and blurb, got #{inspect(other)}")
end
