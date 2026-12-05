defmodule TalesForge.CharacterCreation.Read.Aliases do
  @moduledoc """
  The exact, free first read of the player's line: the canon people, class
  and origin it names, and a name it gives (`TalesForge.CharacterCreation.Read`).

  A canon entry is named by its label or id, a few common forms ("dwarven",
  "innkeeper") and plurals, as a whole word. The words that named it ("ex-miner",
  "dwarven") are kept with it. A word that is both a class and an origin
  ("thief") is the origin after "ex-", "former", "retired", "once a",
  "used to be a" or "past as", else the class. A word after "not", "no",
  "never" or "n't" (within three words) names nothing. The first entry named
  in the line wins for each kind.
  """

  alias TalesForge.Game.WorldCanon

  @forms %{
    "dwarf" => ["dwarven", "dwarvish", "dwarves"],
    "elf" => ["elven", "elvish", "elves"],
    "gnome" => ["gnomish"],
    "half_elf" => ["half-elf", "half-elven", "half elf"],
    "halfling" => ["hobbit"],
    "innkeep" => ["innkeeper"],
    "laborer" => ["labourer", "labor", "labour"],
    "thief" => ["thieves"]
  }
  @past ~r/(?:\bex-|\bformer\s+|\bretired\s+|\bonce\s+(?:an?\s+)?|\bused\s+to\s+be\s+(?:an?\s+)?|\bpast\s+as\s+(?:an?\s+)?)$/iu
  @negation ~r/\b(?:not|no|never|nor)\b|n't\b/iu
  @name ~r/\b(?i:my name is|his name is|her name is|their name is|name (?:him|her|them)|named|called)\s+(\p{Lu}[\p{L}'’-]+(?:\s+\p{Lu}[\p{L}'’-]+)?)/u

  @doc """
  The writes the line names: `{key, id, words}` for `"people"`, `"class"`,
  `"origin"` and `"name"`.

      iex> canon = TalesForge.Game.WorldCanon.load("tin_valley")
      iex> TalesForge.CharacterCreation.Read.Aliases.read("I think he should be an ex-miner", canon)
      [{"origin", "miner", "ex-miner"}]
  """
  @spec read(String.t(), WorldCanon.t()) :: [{String.t(), String.t(), String.t()}]
  def read(line, %WorldCanon{} = canon) do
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
    do: MapSet.member?(both, id) and kind == "origin" != past_cue?(words)

  defp past_cue?(words), do: Regex.match?(~r/^(?:ex-|former|retired|once|used|past)/iu, words)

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

    case Regex.run(@past, before, return: :index) do
      [{cue, _}] -> {kind, entry.id, binary_part(line, cue, at + len - cue), cue}
      nil -> {kind, entry.id, binary_part(line, at, len), at}
    end
  end
end
