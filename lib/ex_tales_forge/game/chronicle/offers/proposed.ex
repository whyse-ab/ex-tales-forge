defmodule TalesForge.Game.Chronicle.Offers.Proposed do
  @moduledoc """
  The `:proposed` exchange of an open offer (decision 0132, #1292).
  """

  alias TalesForge.Game.Chronicle.Exchange
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Pricing

  @type t :: %{
          status: :proposed,
          proposed_by: String.t(),
          to: String.t() | nil,
          exchange: Exchange.t(),
          seller: String.t(),
          item: String.t(),
          quantity: pos_integer(),
          copper: integer()
        }

  @spec proposed(
          [Facts.row()],
          {String.t(), String.t() | nil, String.t(), pos_integer(), integer()}
        ) ::
          map()
  def proposed(rows, {seller, to, item, n, copper}) do
    fact = %{
      "fact" => "offer",
      "status" => "proposed",
      "proposed_by" => seller,
      "to" => to,
      "exchange" => %{
        "holder_a" => Facts.stock_holder(rows, seller),
        "holder_b" => to,
        "out_a" => %{"items" => %{item => n}},
        "out_b" => %{"coins" => copper}
      }
    }

    %{fact | "exchange" => put_served(fact["exchange"], item)}
  end

  defp put_served(exchange, "room_night"), do: Map.put(exchange, "into_b", "gone")
  defp put_served(exchange, _item), do: exchange

  @spec open([Facts.row()], String.t()) :: t() | nil
  def open(rows, listener) do
    with %{} = offer <- TalesForge.Game.Chronicle.Offers.Open.find(rows, listener),
         do: view(rows, listener, offer)
  end

  defp view(rows, listener, offer) do
    seller = offer["proposed_by"]
    stored = offer["exchange"]
    [{item, n}] = Map.to_list(stored["out_a"]["items"])

    copper =
      Pricing.offer_copper(rows, listener, %{
        "seller" => seller,
        "item" => item,
        "quantity" => n,
        "copper" => stored["out_b"]["coins"]
      })

    %{
      status: :proposed,
      proposed_by: seller,
      to: offer["to"],
      seller: seller,
      item: item,
      quantity: n,
      copper: copper,
      exchange: %Exchange{
        holder_a: Facts.stock_holder(rows, seller),
        holder_b: listener,
        out_a: %{items: %{item => n}},
        out_b: %{coins: copper},
        into_b: stored["into_b"]
      }
    }
  end
end
