defmodule TalesForge.Game.Checks.NarrationGuard.Trade do
  @moduledoc """
  The narration guard on a price question to a seller (#989, decision 0053,
  `TalesForge.Game.Checks.NarrationGuard`). The engine opened the offer, or
  the seller tells the inventory. The narration may quote only those prices,
  and it may not tell a payment or hand over goods: the player pays only
  with `/accept`. The replacement line is the offer, or the inventory and prices.
  """

  alias TalesForge.Game.Chronicle.Say
  alias TalesForge.Game.Chronicle.Say.Trade, as: Facts
  alias TalesForge.Game.Turn.State

  @paid_re ~r/\b(?:pays?|paid|payment|counts?\s+out|counted\s+out|your\s+change)\b/
  @handed_re ~r/\b(?:hands?|gives?|passes|slides|serves|sets|pours)\s+(?:you|it|over|a|an|the|your)\b/

  @doc "The facts of the price question in the `/say` of `turn`, or nil."
  @spec of(State.t()) :: Facts.t() | nil
  def of(%State{} = turn) do
    case Say.read(turn) do
      %{trade: trade} -> trade
      _no_say -> nil
    end
  end

  @doc "The guard `facts` with the price question of `turn`: its facts, and the seller who speaks."
  @spec put(map(), State.t()) :: map()
  def put(facts, %State{} = turn) do
    case of(turn) do
      nil -> facts
      trade -> Map.merge(facts, %{trade: trade, trader: trade.seller})
    end
  end

  @doc """
  The findings on the lower-case `text` for the price question `trade`: a
  price that is not one of its prices, a told payment, goods handed over.
  `amounts` are the coin amounts of `text`: each phrase, its copper, and true
  when its sentence tells the player's own coins.
  """
  @type trade :: %{
          required(:seller) => String.t(),
          required(:offer) => %{item: String.t(), copper: integer()} | nil,
          required(:items) => [%{item: String.t(), copper: integer()}],
          optional(:heard) => String.t()
        }

  @spec check([{String.t(), integer(), boolean()}], String.t(), trade() | nil) :: [map()]
  def check(_amounts, _text, nil), do: []

  def check(amounts, text, trade) do
    check_prices(amounts, trade) ++
      for([phrase] <- Regex.scan(@paid_re, text), do: %{kind: :coins, detail: phrase}) ++
      for [phrase] <- Regex.scan(@handed_re, text), do: %{kind: :goods, detail: phrase}
  end

  @doc false
  @spec check_prices([{String.t(), integer(), boolean()}], trade() | nil) :: [map()]
  def check_prices(_amounts, nil), do: []

  def check_prices(amounts, trade) do
    prices = prices(trade)

    for {phrase, copper, false} <- amounts,
        copper not in prices,
        do: %{kind: :price, detail: phrase}
  end

  @doc "The line that replaces a flagged narration: the seller says the offer, or the inventory."
  @spec replacement(trade()) :: String.t()
  def replacement(%{seller: who, offer: %{item: item, copper: copper}}),
    do: "#{who} says, \"#{String.capitalize(item)}, #{TalesForge.World.money(copper)}.\""

  def replacement(%{seller: who, items: inventory}),
    do: "#{who} says, \"I have #{Facts.list(inventory)}.\""

  defp prices(%{offer: %{copper: copper}}), do: [copper]
  defp prices(%{items: inventory}), do: Enum.map(inventory, & &1.copper)
end
