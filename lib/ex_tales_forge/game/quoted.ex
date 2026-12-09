defmodule TalesForge.Game.Quoted do
  @moduledoc """
  Quoted speech is talk, not the player's action: the words that name a
  fight or an item are the ones outside the quotes. Goods are the one
  exception (`TalesForge.Game.QuotedOrder`, decision 0007).

      iex> TalesForge.Game.Quoted.strip(~s(I buy the stew and say "keep the ale"))
      "I buy the stew and say  "
  """

  @speech ~r/"[^"]*"|\x{201C}[^\x{201D}]*\x{201D}/u

  @doc "`text` with its quoted speech replaced by a space."
  @spec strip(String.t() | nil) :: String.t()
  def strip(text), do: Regex.replace(@speech, to_string(text), " ")
end
