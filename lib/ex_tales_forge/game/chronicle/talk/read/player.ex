defmodule TalesForge.Game.Chronicle.Talk.Read.Player do
  @moduledoc "The text outside quoted speech, and whether the actor is a player, for the free-text reads (#1274, #1312). Pure."

  alias TalesForge.Game.Chronicle.Facts

  @quoted ~r/"[^"]*"|\x{201C}[^\x{201D}]*\x{201D}/u

  @spec outside_quotes(String.t()) :: String.t()
  def outside_quotes(text), do: Regex.replace(@quoted, text, " ")

  @spec player?([Facts.row()], String.t()) :: boolean()
  def player?(rows, actor),
    do: Enum.any?(Facts.facts(rows, "player"), &(&1["who"] == actor))
end
