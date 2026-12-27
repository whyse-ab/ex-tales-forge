defmodule TalesForge.Game.Chronicle.Talk.Read.Door do
  @moduledoc "Free text that opens the door or goes in becomes `/go door` before the Jev slot call (#1312). Pure."

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts

  @quoted ~r/"[^"]*"|\x{201C}[^\x{201D}]*\x{201D}/u
  @door ~r/\bopen(?:s|ing)? (?:the |a )?(?:\w+ )?door\b|\b(?:go|going|step|stepping|walk|walking|head|heading) (?:in|inside)\b|^\s*(?:i\s+)?enter\b/iu

  @spec read([Facts.row()], String.t(), String.t()) :: Command.t() | nil
  def read(rows, actor, text) do
    action = Regex.replace(@quoted, text, " ")

    if player?(rows, actor) and Regex.match?(@door, action) do
      case Commands.parse({rows, actor}, "/go door") do
        {:ok, command} -> %{command | input: text}
        _other -> nil
      end
    end
  end

  defp player?(rows, actor),
    do: Enum.any?(Facts.facts(rows, "player"), &(&1["who"] == actor))
end
