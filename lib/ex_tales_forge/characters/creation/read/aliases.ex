defmodule TalesForge.Characters.Creation.Read.PastCue do
  @moduledoc """
  The one list of words that put a canon entry in the character's past
  ("ex-miner", "former miner", "used to be a miner"), shared by the exact read
  (`TalesForge.Characters.Creation.Read.Aliases`) and by what Jev may keep
  (`TalesForge.Characters.Creation.Read.Jev.Writes`). A past phrase counts only
  when it names the origin entry itself; "on the run from the Grey Consortium"
  names none.
  """

  # Regex sources: a cue, and the article that may follow it.
  @article ~S"(?:an?\s+)?"
  @cues [
    ~S"ex-",
    ~S"former\s+",
    ~S"retired\s+",
    ~S"once\s+" <> @article,
    ~S"used\s+to\s+be\s+" <> @article,
    ~S"past\s+as\s+" <> @article,
    ~S"worked\s+as\s+" <> @article
  ]
  @any Enum.join(@cues, "|")
  @ending Regex.compile!("(?<!\\p{L})(?:" <> @any <> ")$", "iu")
  @starting Regex.compile!("^(?:" <> @any <> ")", "iu")

  @doc """
  Where the cue that ends `before` (the text ahead of a named word) starts, or
  `nil` when the word has no cue right before it.

      iex> TalesForge.Characters.Creation.Read.PastCue.start_in("a surly ex-")
      {:ok, 8}
      iex> TalesForge.Characters.Creation.Read.PastCue.start_in("he worked as an ")
      {:ok, 3}
      iex> TalesForge.Characters.Creation.Read.PastCue.start_in("a surly ")
      nil
  """
  @spec start_in(String.t()) :: {:ok, non_neg_integer()} | nil
  def start_in(before) do
    case Regex.run(@ending, before, return: :index) do
      [{at, _len}] -> {:ok, at}
      nil -> nil
    end
  end

  @doc """
  True when `words`, the words that named an entry, open with a past cue.

      iex> TalesForge.Characters.Creation.Read.PastCue.starts?("used to be a miner")
      true
      iex> TalesForge.Characters.Creation.Read.PastCue.starts?("miner")
      false
  """
  @spec starts?(String.t()) :: boolean()
  def starts?(words), do: Regex.match?(@starting, words)
end

defmodule TalesForge.Characters.Creation.Read.Aliases do
  @moduledoc """
  The exact, free first read of the player's line: the canon people, class
  and origin it names, and a name it gives (`TalesForge.Characters.Creation.Read`).

  A canon entry is named by its label or id, a few common forms ("dwarven",
  "innkeeper", "wizard" for the scholar) and plurals, as a whole word. The words that named it ("ex-miner",
  "dwarven") are kept with it. A word that is both a class and an origin
  ("thief") is the origin after "ex-", "former", "retired", "once a",
  "used to be a", "past as" or "worked as" (`PastCue`), else the class. A word after "not", "no",
  "never" or "n't" (within three words) names nothing. The first entry named
  in the line wins for each kind.
  """

  alias TalesForge.Characters.Creation.Read.PastCue
  alias TalesForge.World.Adventures.Canon

  @forms Map.merge(TalesForge.Characters.Class.words(), %{
           "dwarf" => ["dwarven", "dwarvish", "dwarves"],
           "elf" => ["elven", "elvish", "elves"],
           "half_elf" => ["half-elf", "half-elven", "half elf"],
           "halfling" => ["hobbit"],
           "innkeep" => ["innkeeper"],
           "laborer" => ["labourer", "labor", "labour"],
           "thief" => ["thieves"]
         })
  @negation ~r/\b(?:not|no|never|nor)\b|n't\b/iu
  @name ~r/\b(?:(?i:my name is|his name is|her name is|their name is|name (?:him|her|them)|named|called)|I am|I'm|I’m)\s+(\p{Lu}[\p{L}'’-]+(?:\s+\p{Lu}[\p{L}'’-]+)?)/u

  @doc """
  The writes the line names: `{key, id, words}` for `"people"`, `"class"`,
  `"origin"` and `"name"`.

      iex> canon = TalesForge.World.Adventures.Canon.load("tin_valley")
      iex> TalesForge.Characters.Creation.Read.Aliases.read("I think he should be an ex-miner", canon)
      [{"origin", "miner", "ex-miner"}]
  """
  @spec read(String.t(), Canon.t()) :: [{String.t(), String.t(), String.t()}]
  def read(line, %Canon{} = canon) do
    hits = hits(line, canon)

    Enum.flat_map(~w(people class origin), fn kind ->
      case Enum.find(hits, &(elem(&1, 0) == kind)) do
        {^kind, id, words, _at} -> [{kind, id, words}]
        nil -> []
      end
    end) ++ name(line)
  end

  defp name(line) do
    case Regex.run(@name, line, capture: :all_but_first) do
      [name] -> [{"name", name, name}]
      nil -> []
    end
  end

  # Every naming in the line, in order: {kind, id, words, at}.
  defp hits(line, canon) do
    both = MapSet.intersection(ids(canon.classes), ids(canon.origins))

    [{"people", canon.peoples}, {"class", canon.classes}, {"origin", canon.origins}]
    |> Enum.flat_map(fn {kind, entries} -> for e <- entries, e.id != "none", do: {kind, e} end)
    |> Enum.flat_map(&find(line, &1))
    |> Enum.reject(&wrong_side?(&1, both))
    |> Enum.sort_by(&elem(&1, 3))
  end

  defp ids(entries), do: MapSet.new(entries, & &1.id)

  # A word that is both a class and an origin is the origin only after a past cue.
  defp wrong_side?({kind, id, words, _at}, both),
    do: MapSet.member?(both, id) and kind == "origin" != PastCue.starts?(words)

  defp find(line, {_kind, entry} = named) do
    terms(entry)
    |> Enum.flat_map(&matches(line, &1))
    |> Enum.take(1)
    |> Enum.map(&hit(&1, named, line))
  end

  defp terms(entry) do
    base = [String.downcase(entry.label), String.replace(entry.id, "_", " ")]
    forms = base ++ Map.get(@forms, entry.id, [])
    Enum.uniq(forms ++ Enum.map(forms, &(&1 <> "s")))
  end

  defp matches(line, term) do
    ~r/(?<!\p{L})#{Regex.escape(term)}(?![\p{L}-])/iu
    |> Regex.scan(line, return: :index)
    |> Enum.map(fn [{at, len}] -> {at, len} end)
    |> Enum.reject(fn {at, _len} -> negated?(binary_part(line, 0, at)) end)
  end

  @doc "True when `before`, the text ahead of a word, holds a negation in its last three words."
  @spec negated?(String.t()) :: boolean()
  def negated?(before) do
    before
    |> String.split(~r/\s+/u, trim: true)
    |> Enum.take(-3)
    |> Enum.join(" ")
    |> then(&Regex.match?(@negation, &1))
  end

  defp hit({at, len}, {kind, entry}, line) do
    before = binary_part(line, 0, at)

    case PastCue.start_in(before) do
      {:ok, cue} -> {kind, entry.id, binary_part(line, cue, at + len - cue), cue}
      nil -> {kind, entry.id, binary_part(line, at, len), at}
    end
  end
end
