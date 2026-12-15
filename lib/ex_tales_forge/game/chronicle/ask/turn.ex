defmodule TalesForge.Game.Chronicle.Ask.Turn do
  @moduledoc """
  Which text a turn plays (#899). An `/ask` is answered by the NPC in a
  turn, so the turn plays the ask command, which `Chronicle.Ask` reads from
  the turn's raw action. Any other text plays as it is.
  """

  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Talk

  @doc "The text the turn for `text` plays: the ask command for an ask, else `text`."
  @spec action(Ecto.UUID.t(), String.t(), keyword()) :: String.t()
  def action(session_id, text, opts) do
    trimmed = String.trim(text)

    cond do
      opts[:clarification_id] -> text
      ask?(trimmed) -> trimmed
      command = mapped(session_id, text) -> command
      true -> text
    end
  end

  defp ask?(text), do: text |> String.downcase() |> String.starts_with?("/ask ")

  defp mapped(session_id, text) do
    with false <- String.starts_with?(String.trim(text), "/"),
         actor when is_binary(actor) <- Cast.player(session_id),
         %{outcome: {:ask, _args}, command: command} <- Talk.player(session_id, actor, text) do
      command
    else
      _other -> nil
    end
  end
end
