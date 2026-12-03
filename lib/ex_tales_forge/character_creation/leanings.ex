defmodule TalesForge.CharacterCreation.Leanings do
  @moduledoc """
  The GM's leanings for a character: words, never numbers.

  Each stat (`str` … `cha`) may be `strong` or `weak`, and each OCEAN trait
  (`openness` … `neuroticism`) `higher` or `lower`. The GM sends them in the
  creation reply (optional, `null` until the player has said something that
  justifies one); `TalesForge.CharacterCreation.Derive` turns them into numbers.

  At most two stats are `strong` and at most two `weak`. JSON Schema cannot
  say that, so a reply with more is not refused: the extras are dropped in stat
  order (STR, DEX, CON, INT, WIS, CHA). Leanings merge like the other agreed
  fields: a later reply's leaning replaces the agreed one, and a `null` keeps it.
  """

  @stats ~w(str dex con int wis cha)
  @traits ~w(openness conscientiousness extraversion agreeableness neuroticism)
  @stat_words %{"strong" => :strong, "weak" => :weak}
  @trait_words %{"higher" => :higher, "lower" => :lower}
  @most 2

  @type t :: %{optional(String.t()) => :strong | :weak | :higher | :lower}

  @doc "The reply keys: the six stats, then the five traits."
  @spec keys() :: [String.t()]
  def keys, do: @stats ++ @traits

  @doc "The schema properties, in the #720 shape: a nullable string with an enum."
  @spec schema() :: [{String.t(), map()}]
  def schema do
    stat = %{"type" => ["string", "null"], "enum" => Map.keys(@stat_words) ++ [nil]}
    trait = %{"type" => ["string", "null"], "enum" => Map.keys(@trait_words) ++ [nil]}
    Enum.map(@stats, &{&1, stat}) ++ Enum.map(@traits, &{&1, trait})
  end

  @doc "The leanings of a decoded reply, clamped; `{:error, :bad_leaning}` for a word it does not know."
  @spec parse(map()) :: {:ok, t()} | {:error, :bad_leaning}
  def parse(raw) when is_map(raw) do
    words = Enum.map(@stats, &{&1, @stat_words}) ++ Enum.map(@traits, &{&1, @trait_words})

    with {:ok, leanings} <- Enum.reduce_while(words, {:ok, %{}}, &read(raw, &1, &2)),
         do: {:ok, clamp(leanings)}
  end

  defp read(raw, {key, allowed}, {:ok, acc}) do
    case word(raw[key], allowed) do
      {:ok, nil} -> {:cont, {:ok, acc}}
      {:ok, leaning} -> {:cont, {:ok, Map.put(acc, key, leaning)}}
      :error -> {:halt, {:error, :bad_leaning}}
    end
  end

  defp word(nil, _allowed), do: {:ok, nil}
  defp word(value, allowed), do: Map.fetch(allowed, value)

  @doc "At most two `strong` and two `weak` stats, the first ones in stat order."
  @spec clamp(t()) :: t()
  def clamp(leanings) do
    Enum.reduce([:strong, :weak], leanings, fn leaning, acc ->
      extras = @stats |> Enum.filter(&(acc[&1] == leaning)) |> Enum.drop(@most)
      Map.drop(acc, extras)
    end)
  end

  @doc "The agreement's leanings after a later reply: its leanings win, a missing one is kept."
  @spec merge(t() | nil, t() | nil) :: t()
  def merge(old, new), do: clamp(Map.merge(old || %{}, new || %{}))

  @doc ~s(The leaning of `stat` (`"STR"` … `"CHA"`\), or `nil`.)
  @spec stat(t(), String.t()) :: :strong | :weak | nil
  def stat(leanings, stat), do: Map.get(leanings, String.downcase(stat))

  @doc "The leanings as words, for the GM's table note."
  @spec describe(t() | nil) :: String.t()
  def describe(leanings) when leanings in [nil, %{}], do: "none yet"

  def describe(leanings) do
    keys()
    |> Enum.filter(&Map.has_key?(leanings, &1))
    |> Enum.map_join(", ", &"#{&1} #{leanings[&1]}")
  end
end
