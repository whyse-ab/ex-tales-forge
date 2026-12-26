defmodule TalesForge.Game.Chronicle.Commands.Accept do
  @moduledoc """
  The /accept command: the actor buys the goods of the open offer (the
  checks of a buy).

  `settle/3` is the one settle path of an open offer, and `sale/3` is the
  one sale of goods from a seller (decision 0081).
  """

  alias TalesForge.Game.Chronicle.Commands.Checks
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Exchange
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.World

  @behaviour Grammar

  @impl true
  def grammar,
    do: Map.put(Grammar.new("/accept", "Accept the offer made to you.", []), :needs, :open_offer)

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, buyer, _args) do
    with {:ok, offer} <- Offers.open_offer(rows, buyer), do: settle(rows, buyer, offer)
  end

  @doc "The one settle path of an open offer: `/accept`, and a `/buy` that names it."
  @spec settle([Facts.row()], String.t(), map()) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def settle(rows, buyer, %{seller: seller, item: item, quantity: n, copper: copper} = offer) do
    with {:ok, facts} <- Exchange.commit(rows, buyer, offer.exchange) do
      {:ok, [Offers.close_offer(offer) | facts],
       "You buy #{Checks.some(rows, item, n)} from #{Facts.name(rows, seller)} for #{World.money(copper)}."}
    end
  end

  @doc """
  The facts and the line of a sale of `n` of `item` from `seller` to `buyer`
  for `copper`. A room for the night is served, so it goes to "gone".
  """
  @spec sale([Facts.row()], String.t(), {String.t(), String.t(), pos_integer(), pos_integer()}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def sale(rows, buyer, {seller, item, n, copper}) do
    stock = Facts.stock_holder(rows, seller)
    served = if item == "room_night", do: "gone", else: buyer

    exchange = %{
      %Exchange{
        holder_a: stock,
        out_a: %{items: %{item => n}},
        holder_b: buyer,
        out_b: %{coins: copper}
      }
      | into_b: served
    }

    with {:ok, facts} <- Exchange.commit(rows, buyer, exchange) do
      {:ok, facts,
       "You buy #{Checks.some(rows, item, n)} from #{Facts.name(rows, seller)} for #{World.money(copper)}."}
    end
  end
end
