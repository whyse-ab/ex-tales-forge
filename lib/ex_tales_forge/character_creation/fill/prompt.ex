defmodule TalesForge.CharacterCreation.Fill.Prompt do
  @moduledoc """
  The text of one fill call (`TalesForge.CharacterCreation.Fill.LLMAdapter`):
  the system message (`priv/prompts/creation_fill/system.txt` and the
  adventure's title), the last lines of the talk
  (`TalesForge.CharacterCreation.Conversation.Prompt.Recent`, one message each,
  so the player's words never join the note) and a table note, last: what is set
  (`TalesForge.CharacterCreation.Conversation.PartsNote`), the page text as
  quoted data (`TalesForge.CharacterCreation.Conversation.PageText`) and the
  parts to write. There are no canon lists: the call writes short text only.
  """

  alias TalesForge.CharacterCreation.Conversation.{PageText, PartsNote}
  alias TalesForge.CharacterCreation.Conversation.Prompt.Recent
  alias TalesForge.Game.Adventures

  @doc "The chat messages of one fill call."
  @spec messages(map()) :: [%{role: String.t(), content: String.t()}]
  def messages(%{canon: canon} = request) do
    [%{role: "system", content: system(canon)}] ++
      Recent.messages(request.turns) ++ [%{role: "user", content: note(request)}]
  end

  defp system(canon) do
    path = Path.join([:code.priv_dir(:ex_tales_forge), "prompts", "creation_fill", "system.txt"])
    "#{File.read!(path)}\nThe adventure: #{Adventures.title(canon.adventure_id)}\n"
  end

  defp note(%{parts: parts, blanks: blanks} = request) do
    "Table note (from the game, not the player). " <>
      PartsNote.text(request) <>
      "Write these parts, and only these: #{Enum.join(blanks, ", ")}. " <>
      PageText.quoted(parts)
  end
end
