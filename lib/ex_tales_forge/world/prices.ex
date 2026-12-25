defmodule TalesForge.World.Prices do
  @moduledoc """
  Copper as the coins a person says, and trust-driven price margins.
  """

  alias TalesForge.World.Coins
  alias TalesForge.World.Prices.Margin

  @doc """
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

  @doc false
  @spec for_trust(non_neg_integer(), number()) :: pos_integer()
  defdelegate for_trust(base_copper, trust), to: Margin
end
