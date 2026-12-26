defmodule TalesForge.Game.Chronicle.Offers do
  @moduledoc """
  The open offer of the chronicle (#915). Reads offer facts with trust pricing.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Pricing

  @spec open([Facts.row()], String.t()) :: Facts.offer() | nil
  def open(rows, listener) do
    case __MODULE__.Open.find(rows, listener) do
      nil -> nil
      offer -> offer(rows, listener, offer)
    end
  end

  defp offer(rows, listener, offer) do
    %{
      seller: offer["seller"],
      to: offer["to"],
      item: offer["item"],
      quantity: Map.get(offer, "quantity", 1),
      copper: Pricing.offer_copper(rows, listener, offer)
    }
  end
end
