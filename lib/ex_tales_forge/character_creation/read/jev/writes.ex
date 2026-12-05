defmodule TalesForge.CharacterCreation.Read.Jev.Writes do
  @moduledoc """
  The people, class and origin writes Jev may keep from a reply
  (`TalesForge.CharacterCreation.Read.Jev`).

  A confident choice is kept only when the player's line names that entry
  (`TalesForge.CharacterCreation.Read.Aliases`), a past phrase for an origin
  included ("ex-miner" names miner; `TalesForge.CharacterCreation.Read.PastCue`).
  An inference the line does not name is dropped, so "your words" means the
  player said it; the part stays blank for the pickers. A past phrase that names
  no origin ("on the run from the Grey Consortium") keeps nothing.
  """

  alias TalesForge.CharacterCreation.Read.Aliases
  alias TalesForge.CharacterCreation.Read.PastCue
  alias TalesForge.Game.WorldCanon

  @min_confidence 0.7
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

  defp pick(%{kind: kind, list: list, reply: reply, line: line, canon: canon}) do
    key = @names[kind]
    confidence = get_in(reply, [:confidence, key])
    i = Enum.find_index(@labels, &(&1 == reply[key]))
    entry = i && is_number(confidence) && confidence >= @min_confidence && Enum.at(list, i)

    case entry && named(%{kind: kind, id: entry.id, line: line, canon: canon}) do
      {_k, _id, words} -> [{kind, entry.id, words(kind, words)}]
      _none -> []
    end
  end

  # The player's words kept beside the canon entry: for the origin, the past
  # phrase that names it ("ex-miner"); else nil, so the part shows its canon
  # label alone. Never the whole line.
  defp words("origin", words), do: if(PastCue.starts?(words), do: words)
  defp words(_kind, _words), do: nil

  # The alias read of the line for this entry (a past phrase names an origin
  # through the same terms).
  defp named(%{kind: kind, id: id, line: line, canon: canon}) do
    Enum.find(Aliases.read(line, canon), fn {k, found, _words} -> k == kind and found == id end)
  end
end
