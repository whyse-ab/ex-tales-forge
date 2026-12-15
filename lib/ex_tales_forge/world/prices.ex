defmodule TalesForge.World.Prices do
  @moduledoc """
  Copper as the coins a person says. The price of a thing comes from the
  ledger and the NPC's `price` facts (decisions 0025 and 0028).
  """

  alias TalesForge.World.Coins

  @doc """
  Copper as the coins a person would say.

      iex> TalesForge.World.Prices.money(30)
      "3 silver"
      iex> TalesForge.World.Prices.money(535)
      "1 gold 3 silver 5 copper"
      iex> TalesForge.World.Prices.money(0)
      "0 copper"
  """
  @spec money(non_neg_integer()) :: String.t()
  def money(copper) when is_integer(copper) do
    coins = Coins.normalize_coins(%{"copper" => copper})

    said =
      for unit <- ~w(gold silver copper), coins[unit] > 0, do: "#{coins[unit]} #{unit}"

    if said == [], do: "0 copper", else: Enum.join(said, " ")
  end
end
