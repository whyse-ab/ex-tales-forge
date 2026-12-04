defmodule TalesForge.CharacterCreation.Conversation.Prompt do
  @moduledoc """
  The text of one creation GM call (`Conversation.LLMAdapter`): the system
  message and the table note.

  The system message is `priv/prompts/creation_gm/system.txt`, the adventure's
  title and the three canon lists (id, label, blurb). It is the same from turn
  to turn, so the provider's prompt cache reuses it. The table note is the
  last, uncached message: what is already set (`Conversation.PartsNote`) and,
  once the tale can begin, every part and the paragraph so far
  (`TalesForge.CharacterCreation.Parts`). The last lines of the talk are not
  in the note. They are separate messages (`Prompt.Recent`), so player text
  cannot pose as the note.
  """

  alias TalesForge.CharacterCreation.Conversation.PartsNote
  alias TalesForge.CharacterCreation.Conversation.Prompt.Recent
  alias TalesForge.CharacterCreation.{Leanings, Parts}
  alias TalesForge.Game.Adventures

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
    ready = Parts.ready?(parts)
    slip = Map.get(request, :slip) || %{}

    "Table note (from the game, not the player). " <>
      PartsNote.text(request) <>
      state(ready, parts, slip)
  end

  defp state(false, _parts, slip) do
    "The slip so far: name #{slip.name || "none yet"}; origin #{slip.origin || "none yet"}; " <>
      "line #{slip.line || "none yet"}."
  end

  defp state(true, parts, slip) do
    "The core is set and the player may keep adding detail until they begin the tale. " <>
      "So far: name #{Parts.value(parts, "name")}; people #{Parts.value(parts, "people")}; " <>
      "class #{Parts.value(parts, "class")}; origin #{Parts.value(parts, "origin")}; " <>
      "line #{slip.line || "none yet"}; appearance #{slip.appearance || "none yet"}; " <>
      "personality #{slip.personality || "none yet"}; " <>
      "leanings #{Leanings.describe(Parts.leanings(parts))}; " <>
      "paragraph: #{Parts.value(parts, "paragraph") || "none yet"} " <>
      "Fold what they just said into the paragraph, the cues and the leanings. You never end the talk."
  end
end
