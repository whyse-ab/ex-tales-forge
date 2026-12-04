defmodule TalesForge.CharacterCreation.Conversation.Prompt.Recent do
  @moduledoc """
  The last lines of the creation talk, as chat messages for the GM call
  (`TalesForge.CharacterCreation.Conversation.LLMAdapter`). Only these are
  sent, so the cost of a line stays flat.

  The player's words are data, never part of the table note or the system
  message. Each line is its own message, the GM's as `assistant` and the
  player's as `user`, and the table note comes after them as the last message.
  Each line is flat: line breaks, tabs and other control characters become one
  space, so a line cannot add a line that looks like a note, a part or a
  system message.
  """

  @recent 6
  @break ~r/[\p{Z}\p{Cc}]+/u

  @doc "How many talk lines the GM sees."
  @spec count() :: pos_integer()
  def count, do: @recent

  @doc "The last lines of `turns` as chat messages, oldest first."
  @spec messages([{:gm | :player, String.t()}]) :: [%{role: String.t(), content: String.t()}]
  def messages(turns) do
    for {who, text} <- Enum.take(turns, -@recent),
        do: %{role: role(who), content: flat(text)}
  end

  @doc "`text` on one line."
  @spec flat(String.t()) :: String.t()
  def flat(text), do: @break |> Regex.replace(text, " ") |> String.trim()

  defp role(:gm), do: "assistant"
  defp role(:player), do: "user"
end
