defmodule TalesForge.Characters.Creation.Parts.Part do
  @moduledoc """
  One part of the character being created (`TalesForge.Characters.Creation.Parts`):
  its value, who set it (`:player`, `:gm` or `:tweak`), the player's own words
  when the player set it, and the player's line it came from.
  """

  @enforce_keys [:value, :set_by]
  defstruct value: nil, set_by: :gm, words: nil, turn: 0

  @type t :: %__MODULE__{
          value: String.t() | atom(),
          set_by: :player | :gm | :tweak,
          words: String.t() | nil,
          turn: non_neg_integer()
        }

  @doc """
  The part `stored` stands for: a part saved as a plain map (before parts were
  structs) becomes a struct.
  """
  @spec from(t() | map()) :: t()
  def from(%__MODULE__{} = part), do: part

  def from(%{} = stored),
    do: struct!(__MODULE__, Map.take(stored, [:value, :set_by, :words, :turn]))
end

defmodule TalesForge.Characters.Creation.Parts do
  @moduledoc """
  The character being created, part by part (`docs/character-creation-v2-tech-note.md`):
  the name, the sex, the people, the class (calling), the origin (past),
  the stat and OCEAN leanings, the look, how they carry themselves (`carry`)
  and the paragraph (the story). Each part is a
  `Parts.Part`: its value, who set it (`:player`, `:gm` or `:tweak`), the
  player's own words when the player set it, and the player's line it came from.

  `put/3` writes the parts map. A draft is written through
  `TalesForge.Characters.Creation.Declined.put_all/3`, which calls `put_all/3`
  and records declined values. A GM write never replaces a part the player
  (or a tweak) set: the player's word stands until the player changes it. A `nil`
  value writes nothing, so a reply that leaves a part out keeps it. The value
  `:clear` (the player's blank edit) removes the part, so the GM may fill it
  again; the GM cannot clear.

  The parts are what the creation page shows and what `TalesForge.Characters.Creation.Begin`
  makes the character from (`TalesForge.Characters.Creation.LiveSheet`).
  """

  alias TalesForge.Characters.Creation.Leanings
  alias TalesForge.Characters.Creation.Parts.Part

  @core ~w(people class origin)
  @keys ["name", "sex" | @core] ++ Leanings.keys() ++ ["look", "carry", "paragraph"]

  @type by :: :player | :gm | :tweak
  @type t :: %{optional(String.t()) => Part.t()}
  @typedoc "One write: the part, its value and the player's words (or `nil`)."
  @type write :: {String.t(), String.t() | atom() | nil, String.t() | nil}
  @typedoc "Who writes, alone (line 0) or with the player's line it came from."
  @type stamp :: by() | {by(), non_neg_integer()}

  @doc "Every part key: the name, the sex, the core, the leanings, the look, the carry, then the paragraph."
  @spec keys() :: [String.t()]
  def keys, do: @keys

  @doc """
  Writes `{key, value, words}` (`words`: the player's own words, or `nil`) as
  `stamp`: who writes, and the player's line it came from. Returns
  `{:error, :player_set}` when the GM would replace a part the player or a
  tweak set.

      iex> {:ok, parts} = TalesForge.Characters.Creation.Parts.put(%{}, {"origin", "miner", "ex-miner"}, {:player, 2})
      iex> TalesForge.Characters.Creation.Parts.put(parts, {"origin", "soldier", nil}, :gm)
      {:error, :player_set}
  """
  @spec put(t(), write(), stamp()) :: {:ok, t()} | {:error, :player_set}
  def put(parts, write, by) when is_atom(by), do: put(parts, write, {by, 0})

  def put(parts, {key, value, words}, {by, turn})
      when key in @keys and by in [:player, :gm, :tweak] do
    cond do
      is_nil(value) ->
        {:ok, parts}

      value == :clear ->
        if by == :gm, do: {:ok, parts}, else: {:ok, Map.delete(parts, key)}

      by == :gm and owned?(parts[key]) ->
        {:error, :player_set}

      true ->
        {:ok, Map.put(parts, key, %Part{value: value, set_by: by, words: words, turn: turn})}
    end
  end

  defp owned?(%{set_by: by}), do: by in [:player, :tweak]
  defp owned?(nil), do: false

  @doc "Applies each write as `stamp` (`put/3`); a refused write is skipped."
  @spec put_all(t(), [write()], stamp()) :: t()
  def put_all(parts, writes, stamp) do
    Enum.reduce(writes, parts, fn write, acc ->
      case put(acc, write, stamp) do
        {:ok, next} -> next
        {:error, :player_set} -> acc
      end
    end)
  end

  @doc "The value of `key`, or `nil`."
  @spec value(t(), String.t()) :: String.t() | atom() | nil
  def value(parts, key) do
    case parts[key] do
      %Part{value: value} -> value
      nil -> nil
    end
  end

  @doc "The people, class and origin keys that have no value yet."
  @spec missing_core(t()) :: [String.t()]
  def missing_core(parts), do: Enum.reject(@core, &value(parts, &1))

  @doc "True when the people, class and origin are all set: the numbers can be derived."
  @spec core?(t()) :: boolean()
  def core?(parts), do: missing_core(parts) == []

  @doc """
  True when the tale can begin: the core, a name and a sex. The sex is only the
  player's (`TalesForge.Characters.Creation.Sex`), so a new character never
  begins with it unset.
  """
  @spec ready?(t()) :: boolean()
  def ready?(parts), do: named?(parts) and value(parts, "sex") != nil

  @doc "True when the core and a name are set: what the creation GM calls the core being set."
  @spec named?(t()) :: boolean()
  def named?(parts), do: core?(parts) and value(parts, "name") != nil

  @doc "The stat and OCEAN leanings among the parts, at most two strong and two weak."
  @spec leanings(t()) :: Leanings.t()
  def leanings(parts) do
    Leanings.keys()
    |> Enum.flat_map(fn key -> if v = value(parts, key), do: [{key, v}], else: [] end)
    |> Map.new()
    |> Leanings.clamp()
  end

  @doc """
  What `TalesForge.Characters.Creation.Derive` needs for `draft`, or `nil` until
  its people, class and origin are set. Before a name is set the numbers use
  a placeholder name; Begin waits for a real one.
  """
  @spec picks(map()) :: map() | nil
  def picks(%{parts: parts} = draft) do
    if core?(parts) do
      %{
        people: value(parts, "people"),
        class: value(parts, "class"),
        origin: value(parts, "origin"),
        name: value(parts, "name") || "Unnamed",
        seed_key: draft.seed_key,
        leanings: leanings(parts),
        adjustments: Map.get(draft, :adjustments) || []
      }
    end
  end

  def picks(_draft), do: nil

  @doc """
  The writes a validated GM reply holds: its name, leanings, look
  (`appearance`), carry (`personality`) and paragraph. Never the people, class
  or origin: the player sets those.
  """
  @spec writes(map()) :: [write()]
  def writes(proposal) do
    [
      {"name", proposal.name, nil},
      {"look", Map.get(proposal, :appearance), nil},
      {"carry", Map.get(proposal, :personality), nil},
      {"paragraph", Map.get(proposal, :paragraph), nil}
    ] ++ for({key, word} <- Map.get(proposal, :leanings) || %{}, do: {key, word, nil})
  end
end
