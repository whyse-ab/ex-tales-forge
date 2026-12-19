defmodule TalesForge.World.Prices do
  @moduledoc """
  Copper as the coins a person says. The price of a thing comes from the
  ledger and the NPC's `price` facts (decisions 0025 and 0028).

  A price is an integer in copper everywhere in code. `money/1` is the only
  way to state a price to a person or a prompt. Call it as
  `TalesForge.World.money/1` from outside `TalesForge.World`. It always
  states the fewest coins (decision 0081).
  """

  alias TalesForge.World.Coins

  @doc """
  Copper as the coins a person would say, in the fewest coins.

      iex> TalesForge.World.Prices.money(30)
      "3 silver"
      iex> TalesForge.World.Prices.money(0)
      "0 copper"
      iex> TalesForge.World.Prices.money(7)
      "7 copper"
      iex> TalesForge.World.Prices.money(512)
      "1 gold 1 silver 2 copper"
      iex> TalesForge.World.Prices.money(535)
      "1 gold 3 silver 5 copper"
  """
  @spec money(non_neg_integer()) :: String.t()
  def money(copper) when is_integer(copper) do
    coins = Coins.normalize_coins(%{"copper" => copper})

    said =
      for unit <- ~w(gold silver copper), coins[unit] > 0, do: "#{coins[unit]} #{unit}"

    if said == [], do: "0 copper", else: Enum.join(said, " ")
  end
end
