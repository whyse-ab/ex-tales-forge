defmodule TalesForge.Game.AskingPrice do
  @moduledoc """
  The price a seller asks for an item, from the seller's score toward the
  buyer (issue 853, decision 0012). This is the one price rule. The offer
  and the booked trade both use it (the inventory step), so the GM
  only narrates the price.

  **PROVISIONAL:** the thresholds and the 10% live here and nowhere else.
  """

  alias TalesForge.Characters.GameCharacter

  @friendly 0.5
  @hostile -0.5

  @doc """
  The price in copper that `seller` asks for an item listed at `listed`
  copper. The score is `seller.runtime["relationship_score"]`.

    * score +0.5 or more: 10% off, rounded down to whole copper, and at
      least 1c off when the price is above 1c;
    * score -0.5 or less: 10% on, rounded up to whole copper;
    * else the listed price.

      iex> alias TalesForge.Game.AskingPrice
      iex> seller = fn score -> %TalesForge.Characters.GameCharacter{runtime: %{"relationship_score" => score}} end
      iex> Enum.map([0.5, 0.0, -0.5], &AskingPrice.of(seller.(&1), 25))
      [23, 25, 28]
      iex> Enum.map([0.5, 0.0, -0.5], &AskingPrice.of(seller.(&1), 5))
      [4, 5, 6]
      iex> Enum.map([0.5, -0.5], &AskingPrice.of(seller.(&1), 1))
      [1, 2]
  """
  @spec of(GameCharacter.t(), integer()) :: integer()
  def of(%GameCharacter{runtime: runtime}, listed) when is_integer(listed) do
    score = (runtime || %{})["relationship_score"] || 0

    cond do
      score >= @friendly and listed > 1 -> listed - max(div(listed, 10), 1)
      score <= @hostile -> listed + div(listed + 9, 10)
      true -> listed
    end
  end
end
