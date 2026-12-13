defmodule TalesForge.Characters.Creation.Conversation.Prompt do
  @moduledoc """
  The text of one creation GM call (`Conversation.LLMAdapter`): the system
  message and the table note.

  The system message is `priv/prompts/creation_gm/system.txt`, the adventure's
  title and the three canon lists (id, label, blurb). It is the same from turn
  to turn, so the provider's prompt cache reuses it. The table note is the
  last, uncached message: what is already set (`Conversation.PartsNote`, `Conversation.PageText`), the
  leanings once the tale can begin, and the page's text parts (sex, look,
  carry, paragraph) as quoted data, never as instructions
  (`TalesForge.Characters.Creation.Parts`). The last lines of the talk are not
  in the note. They are separate messages (`Prompt.Recent`), so player text
  cannot pose as the note.
  """

  alias TalesForge.Characters.Creation.Conversation.{PageText, PartsNote}
  alias TalesForge.Characters.Creation.Conversation.Prompt.Recent
  alias TalesForge.Characters.Creation.{Leanings, Parts}
  alias TalesForge.World.Adventures

  @doc "The system message for `canon`."
  @spec system(map()) :: String.t()
  def system(canon) do
    path = Path.join([:code.priv_dir(:ex_tales_forge), "prompts", "creation_gm", "system.txt"])

    """
    #{File.read!(path)}
    The adventure: #{Adventures.title(canon.adventure_id)}

    #{list("peoples", canon.peoples)}

    #{list("classes", canon.classes)}

    #{list("origins", canon.origins)}
    """
  end

  defp list(kind, entries) do
    lines = Enum.map_join(entries, "\n", &"- #{&1.id}: #{&1.label}. #{&1.blurb}")
    "Allowed #{kind} (id: label. what it is):\n#{lines}"
  end

  @doc """
  The chat messages of one call: the system message, the last lines of the
  talk (`Prompt.Recent`, one message each) and the table note, last.
  """
  @spec messages(map()) :: [%{role: String.t(), content: String.t()}]
  def messages(%{canon: canon} = request) do
    [%{role: "system", content: system(canon)}] ++
      Recent.messages(Map.get(request, :turns, [])) ++
      [%{role: "user", content: note(request)}]
  end

  @doc "How many talk lines the GM sees (the rest of the transcript is not sent)."
  @spec recent_turns() :: pos_integer()
  defdelegate recent_turns(), to: Recent, as: :count

  @doc "The table note: what the parts hold (see the moduledoc)."
  @spec note(map()) :: String.t()
  def note(request) do
    parts = Map.get(request, :parts, %{})

    "Table note (from the game, not the player). " <>
      PartsNote.text(request) <> state(Parts.named?(parts), parts) <> PageText.quoted(parts)
  end

  defp state(false, _parts), do: "The core is not set yet. "

  defp state(true, parts) do
    "The core is set and the player may keep adding detail until they begin the tale. " <>
      "Leanings: #{Leanings.describe(Parts.leanings(parts))}. Fold what they just say into " <>
      "the paragraph, the appearance, the personality and the leanings. You never end the talk. "
  end
end

defmodule TalesForge.Characters.Creation.Conversation.PartsNote do
  @moduledoc """
  The part of the creation GM's table note (`Conversation.Prompt.note/1`) that
  says what is already set (`TalesForge.Characters.Creation.Parts`): the name,
  people, class and origin, by label, with the player's words when the player
  set them (on one line, so they cannot add a line to the note). The GM must
  not ask about them again, and it does not offer lists of choices. Once the
  people, class and origin are all set it asks for the name next when there is
  none. Empty while nothing is set. Then the values the player declined
  (`TalesForge.Characters.Creation.Declined`), quoted, so the GM never sends
  them again.
  """

  alias TalesForge.Characters.Creation.Conversation.PageText
  alias TalesForge.Characters.Creation.{Declined, Parts}

  @kinds [{"people", :peoples}, {"class", :classes}, {"origin", :origins}]

  @doc "The sentences for the request's `parts` in its `canon` (an empty string when nothing is set)."
  @spec text(map()) :: String.t()
  def text(request) do
    parts = Map.get(request, :parts, %{})
    canon = Map.get(request, :canon)

    case set(parts, canon) do
      [] -> ""
      set -> "Already set: #{Enum.join(set, "; ")}. Do not ask about these again. " <> next(parts)
    end <> Declined.text(Map.get(request, :declined))
  end

  defp set(parts, canon) do
    name =
      if n = Parts.value(parts, "name"),
        do: ["name #{PageText.safe(n)}#{words(parts["name"], n)}"],
        else: []

    name ++
      for {kind, list} <- @kinds, part = parts[kind], part != nil do
        label = label(Map.fetch!(canon, list), part.value)
        "#{kind} #{part.value} (#{label}#{words(part, label)})"
      end
  end

  defp label(entries, id), do: Enum.find_value(entries, id, &(&1.id == id && &1.label))

  defp words(%{set_by: :player, words: words}, shown) when is_binary(words) do
    words = PageText.safe(words)

    if String.downcase(words) == String.downcase(shown),
      do: "",
      else: ", the player's words \"#{words}\""
  end

  defp words(_part, _shown), do: ""

  defp next(parts) do
    cond do
      not Parts.core?(parts) ->
        "Ask only about what is not set, and offer no list of choices. "

      Parts.value(parts, "name") ->
        "People, class and origin are all set. "

      true ->
        "People, class and origin are all set: ask for the name next. "
    end
  end
end
