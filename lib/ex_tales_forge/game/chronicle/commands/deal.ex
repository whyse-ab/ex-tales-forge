defmodule TalesForge.Game.Chronicle.Commands.Deal do
  @moduledoc """
  "deal" or "I'll take it" to the seller of an open offer buys the offered item (#1292).
  """

  alias TalesForge.Game.Chronicle.Commands.TradeWords
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers

  @question_words ~w(what whats how any anything do does have got is are can could
                     may will would which where who)

  @spec reply([Facts.row()], {String.t(), String.t()}, String.t()) :: {:buy, String.t()} | nil
  def reply(rows, {speaker, listener}, words) do
    text = TradeWords.normalize(words)

    with false <- question?(words, text),
         :buy <- TradeWords.intent(text),
         %{seller: ^listener, item: item} <- Offers.open(rows, speaker) do
      {:buy, item}
    else
      _other -> nil
    end
  end

  defp question?(words, text) do
    String.ends_with?(String.trim(words), "?") or
      List.first(String.split(text)) in @question_words
  end
end
