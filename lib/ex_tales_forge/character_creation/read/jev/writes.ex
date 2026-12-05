defmodule TalesForge.CharacterCreation.Read.Jev.Writes do
  @moduledoc """
  The people, class and origin writes Jev may keep from a reply
  (`TalesForge.CharacterCreation.Read.Jev`).

  A confident choice is kept only when the player's line names that entry
  (`TalesForge.CharacterCreation.Read.Aliases`) or, for the origin, when it
  holds a past phrase ("ex-smith"). An inference the line does not name is
  dropped, so "your words" means the player said it; the part stays blank
  for the chips.
  """

  alias TalesForge.CharacterCreation.Read.Aliases
  alias TalesForge.Game.WorldCanon

  @min_confidence 0.7
  @past_phrase ~r/(?<!\p{L})(?:ex-|former\s+|retired\s+|once\s+(?:an?\s+)?|used\s+to\s+be\s+(?:an?\s+)?|past\s+as\s+(?:an?\s+)?|worked\s+as\s+(?:an?\s+)?)\p{L}[\p{L}'’-]*/iu
  @labels for i <- 0..31, do: :"c#{i}"
  @names %{"people" => :people, "class" => :class, "origin" => :origin}

  @doc "The kept writes for each asked kind in `reply`."
  @spec from_reply(map(), %{
          entries: %{String.t() => [WorldCanon.Entry.t()]},
          line: String.t(),
          canon: WorldCanon.t()
        }) :: [{String.t(), String.t(), String.t()}]
  def from_reply(reply, %{entries: entries, line: line, canon: canon}) do
    Enum.flat_map(entries, fn {kind, list} ->
      pick(%{kind: kind, list: list, reply: reply, line: line, canon: canon})
    end)
  end

  @doc """
  The player's words for a `kind` Jev read in `line`: for the origin, the
  phrase that names a past ("ex-smith", "used to be a smith"); else `nil`, so
  the part shows its canon label alone. Never the whole line.

      iex> TalesForge.CharacterCreation.Read.Jev.Writes.words("origin", "A surly dwarven ex-smith, warhammer warrior")
      "ex-smith"
  """
  @spec words(String.t(), String.t()) :: String.t() | nil
  def words("origin", line) do
    case Regex.run(@past_phrase, line) do
      [phrase] -> phrase
      nil -> nil
    end
  end

  def words(_kind, _line), do: nil

  defp pick(%{kind: kind, list: list, reply: reply, line: line, canon: canon}) do
    key = @names[kind]
    confidence = get_in(reply, [:confidence, key])
    i = Enum.find_index(@labels, &(&1 == reply[key]))
    entry = i && is_number(confidence) && confidence >= @min_confidence && Enum.at(list, i)

    if entry && keep?(%{kind: kind, id: entry.id, line: line, canon: canon}),
      do: [{kind, entry.id, words(kind, line)}],
      else: []
  end

  # A named match uses the alias terms (and the class/origin past-cue rule).
  # An off-canon origin is kept only when the line holds a past phrase.
  defp keep?(%{kind: kind, line: line} = ask) do
    named?(ask) or (kind == "origin" and is_binary(words("origin", line)))
  end

  defp named?(%{kind: kind, id: id, line: line, canon: canon}) do
    Enum.any?(Aliases.read(line, canon), fn {k, found, _words} -> k == kind and found == id end)
  end
end
