defmodule TalesForge.CharacterCreation.Conversation.Prompt.Recent do
  @moduledoc """
  The last lines of the creation talk that go in the table note
  (`TalesForge.CharacterCreation.Conversation.Prompt`): only these are sent
  with the parts, so the cost of a line stays flat.
  """

  @recent 6

  @doc "How many talk lines the table note keeps."
  @spec count() :: pos_integer()
  def count, do: @recent

  @doc "The note's closing sentences for `turns`, or an empty string."
  @spec text([{:gm | :player, String.t()}]) :: String.t()
  def text(turns) do
    case Enum.take(turns, -@recent) do
      [] ->
        ""

      shown ->
        " The last lines of the talk:\n" <> Enum.map_join(shown, "\n", &line/1) <> "\n"
    end
  end

  defp line({:gm, text}), do: "Game Master: #{text}"
  defp line({:player, text}), do: "Player: #{text}"
end
