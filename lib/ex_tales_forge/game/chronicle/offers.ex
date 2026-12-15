defmodule TalesForge.Game.Chronicle.Offers do
  @moduledoc """
  The open offer of the chronicle (#915). Pure reads of the `offer` facts.
  """

  alias TalesForge.Game.Chronicle.Facts

  @doc """
  The open offer to `listener`, or nil. An offer with no listener is open
  to everyone but its seller. An offer is open until an `offer` fact closes
  it or a newer offer to the same listener replaces it.
  """
  @spec open([Facts.row()], String.t()) :: Facts.offer() | nil
  def open(rows, listener) do
    offers =
      rows
      |> Facts.facts("offer")
      |> Enum.filter(&(&1["to"] == listener or is_nil(&1["to"])))
      |> Enum.reject(&(&1["seller"] == listener and is_nil(&1["to"])))

    case List.last(offers) do
      %{"open" => false} -> nil
      nil -> nil
      offer -> offer(offer)
    end
  end

  defp offer(offer) do
    %{
      seller: offer["seller"],
      to: offer["to"],
      item: offer["item"],
      quantity: Map.get(offer, "quantity", 1),
      copper: offer["copper"]
    }
  end
end
