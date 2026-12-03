defmodule TalesForge.CharacterCreation.Conversation.Prompt do
  @moduledoc """
  The text of one creation GM call (`Conversation.LLMAdapter`): the system
  message and the table note.

  The system message is `priv/prompts/creation_gm/system.txt`, the adventure's
  title, the three canon lists (id, label, blurb) and an example of the form
  built from that adventure's own labels. It is the same from turn to turn, so
  the provider's prompt cache reuses it. The table note is the last, uncached
  message: the lines the player has left, what is already set
  (`Conversation.PartsNote`), and what is agreed or on the slip so far, which is how the GM can fold each new detail into the paragraph.
  """

  alias TalesForge.CharacterCreation.Conversation.PartsNote
  alias TalesForge.CharacterCreation.{Leanings, Proposal}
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
    #{example(canon)}
    """
  end

  defp list(kind, entries) do
    lines = Enum.map_join(entries, "\n", &"- #{&1.id}: #{&1.label}. #{&1.blurb}")
    "Allowed #{kind} (id: label. what it is):\n#{lines}"
  end

  @sayings ["your quick wits", "being short of coin", "a long road behind you"]

  @doc """
  An example of the form of an options reply, built only from the labels of
  `canon`: three options (a people, a class that is not "No class", an origin),
  each with a short reason. Empty when a list is too short for a natural one.
  """
  @spec example(map()) :: String.t()
  def example(canon) do
    classes = Enum.reject(canon.classes, &(&1.id == "none"))
    triples = [canon.peoples, classes, canon.origins] |> Enum.map(&Enum.take(&1, 3))

    if Enum.all?(triples, &(length(&1) == 3)) do
      options =
        triples
        |> Enum.zip()
        |> Enum.zip(@sayings)
        |> Enum.map_join("; ", fn {{people, class, origin}, saying} ->
          "#{people.label} #{class.label} with a past as #{origin.label} would suit #{saying}"
        end)

      "\nExample of the form, built from the lists above (the player's words and your reasons " <>
        "will differ): if the player said they were quick-witted, short of coin and far from " <>
        "home, you might say: #{options}. Which of those, or someone of your own?\n"
    else
      ""
    end
  end

  @doc "The table note: the lines left and the state of the agreement (see the moduledoc)."
  @spec note(map()) :: String.t()
  def note(%{turns_left: left, slip: slip} = request) do
    agreed = Map.get(request, :agreed)

    "Table note (from the game, not the player). The player has #{max(left, 0)} " <>
      "#{if left == 1, do: "line", else: "lines"} left after this one. " <>
      last_line(left, agreed) <>
      PartsNote.text(request) <>
      state(agreed, slip)
  end

  defp last_line(left, _agreed) when left > 0, do: ""

  defp last_line(_left, nil), do: "This is the player's LAST line: you must accept now. "

  defp last_line(_left, _agreed),
    do: "This is the player's LAST line: fold it in; the page is full after your reply. "

  defp state(nil, slip) do
    "The slip so far: name #{slip.name || "none yet"}; origin #{slip.origin || "none yet"}; " <>
      "line #{slip.line || "none yet"}."
  end

  defp state(%Proposal{} = agreed, slip) do
    "The core is agreed and the player may keep adding detail until they begin the tale. " <>
      "Agreed so far: name #{agreed.name}; people #{agreed.people_id}; class #{agreed.class_id}; " <>
      "origin #{agreed.origin_id}; line #{agreed.line}; appearance #{slip.appearance || "none yet"}; " <>
      "personality #{slip.personality || "none yet"}; " <>
      "leanings #{Leanings.describe(Map.get(agreed, :leanings))}; paragraph: #{agreed.paragraph} " <>
      "Fold what they just said into the paragraph, the cues and the leanings, send every field again, and " <>
      "keep the move accept unless it cannot be played here (then refuse with an alternative). " <>
      "You never end the talk."
  end
end
