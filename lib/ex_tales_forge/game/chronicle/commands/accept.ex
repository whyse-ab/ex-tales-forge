defmodule TalesForge.Game.Chronicle.Commands.Accept do
  @moduledoc """
  The /accept command: the actor buys the goods of the open offer (the
  checks of a buy).

  `settle/3` is the one settle path of an open offer, and `sale/3` is the
  one sale of goods from a seller (decision 0081).
  """

  alias TalesForge.Game.Chronicle.Commands.Checks
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.World

  @behaviour Grammar

  @impl true
  def grammar,
    do: Map.put(Grammar.new("/accept", "Accept the offer made to you.", []), :needs, :open_offer)

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, buyer, _args) do
    with {:ok, offer} <- Checks.open_offer(rows, buyer), do: settle(rows, buyer, offer)
  end

  @doc "The one settle path of an open offer: `/accept`, and a `/buy` that names it."
  @spec settle([Facts.row()], String.t(), Facts.offer()) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def settle(rows, buyer, %{seller: seller, item: item, quantity: n, copper: copper} = offer) do
    with {:ok, facts, line} <- sale(rows, buyer, {seller, item, n, copper}),
         do: {:ok, [Checks.close_offer(offer) | facts], line}
  end

  @doc """
  The facts and the line of a sale of `n` of `item` from `seller` to `buyer`
  for `copper`. A room for the night is served, so it goes to "gone".
  """
  @spec sale([Facts.row()], String.t(), {String.t(), String.t(), pos_integer(), pos_integer()}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def sale(rows, buyer, {seller, item, n, copper}) do
    with {:ok, ^n} <- Checks.stock(rows, seller, {item, n}),
         :ok <- Checks.coin(rows, {buyer, copper}, "you have too little coin") do
      to = if item == "room_night", do: "gone", else: buyer
      facts = Checks.move(rows, {item, n}, {Facts.stock_holder(rows, seller), to})

      {:ok, facts ++ Checks.pay(rows, {buyer, seller}, copper),
       "You buy #{Checks.some(rows, item, n)} from #{Facts.name(rows, seller)} for #{World.money(copper)}."}
    else
      {:ok, _less} -> {:refused, "#{Facts.name(rows, seller)} has no #{Facts.name(rows, item)}"}
      refused -> refused
    end
  end
end
