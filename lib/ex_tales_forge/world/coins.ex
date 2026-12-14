defmodule TalesForge.World.Coins do
  @moduledoc """
  Coins as gold, silver and copper, and their total in copper (10 copper is
  1 silver, 500 copper is 1 gold). The one home of the coin helpers
  (issue 922, issue 920).
  """

  @doc """
  The copper in `coins`, a map of gold, silver and copper (10 copper is
  1 silver, 500 copper is 1 gold). 0 when `coins` is not a map.
  """
  @spec coin_total_copper(map() | term()) :: integer()
  def coin_total_copper(coins) when is_map(coins) do
    coin(coins, "gold") * 500 + coin(coins, "silver") * 10 + coin(coins, "copper")
  end

  def coin_total_copper(_coins), do: 0

  @doc """
  `coins` with `amount_copper` taken away, converted up to gold, silver and
  copper. Raises `ArgumentError` when `coins` holds less than the amount.
  """
  @spec deduct_coins(map(), non_neg_integer()) :: map()
  def deduct_coins(coins, amount_copper) do
    total = coin_total_copper(coins)

    if total < amount_copper do
      raise ArgumentError, "Insufficient funds (have #{total}c, need #{amount_copper}c)."
    end

    copper_to_coins(total - amount_copper)
  end

  @doc "`coins` with `amount_copper` added, converted up to gold, silver and copper."
  @spec add_coins(map(), integer()) :: map()
  def add_coins(coins, amount_copper),
    do: copper_to_coins(coin_total_copper(coins) + amount_copper)

  @doc """
  The same coins converted up: 10 copper is 1 silver and 500 copper is 1 gold.
  The total stays the same; gold, silver and copper are always present.

      iex> TalesForge.World.Coins.normalize_coins(%{"gold" => 0, "silver" => 20, "copper" => 300})
      %{"gold" => 1, "silver" => 0, "copper" => 0}
      iex> TalesForge.World.Coins.normalize_coins(%{"silver" => 100, "copper" => 505})
      %{"gold" => 3, "silver" => 0, "copper" => 5}
  """
  @spec normalize_coins(map() | nil) :: %{String.t() => non_neg_integer()}
  def normalize_coins(nil), do: normalize_coins(%{})

  def normalize_coins(coins) do
    total = max(0, coin_total_copper(coins))

    %{
      "gold" => div(total, 500),
      "silver" => div(rem(total, 500), 10),
      "copper" => rem(total, 10)
    }
  end

  defp coin(coins, key), do: whole(Map.get(coins, key))
  defp whole(value) when is_integer(value), do: value
  defp whole(value) when is_float(value), do: trunc(value)
  defp whole(value) when is_binary(value), do: String.to_integer(value)
  defp whole(_none), do: 0

  # The coins of `total` copper, without the units that are 0.
  defp copper_to_coins(total),
    do: :maps.filter(fn _unit, n -> n > 0 end, normalize_coins(%{"copper" => total}))
end
