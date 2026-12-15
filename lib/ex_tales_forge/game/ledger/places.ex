defmodule TalesForge.Game.Ledger.Places do
  @moduledoc """
  The places of the ledger for Jev's catalogue (#947, decision 0037).
  """

  alias TalesForge.Game.Ledger.Facts

  @doc "The places the actor can name: each place's name in lower case."
  @spec names([Facts.row()]) :: [String.t()]
  def names(rows) do
    for {id, place} <- Enum.sort(Facts.world(rows)["locations"]),
        do: String.downcase(place["name"] || id)
  end
end
