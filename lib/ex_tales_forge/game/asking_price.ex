defmodule TalesForge.Game.AskingPrice do
  @moduledoc """
  The price a seller asks for an item, from the seller's score toward the
  buyer (issue 853, decision 0012). This is the one price rule. The offer
  and the booked trade both use it (the inventory step), so the GM
  only narrates the price.

  **PROVISIONAL:** the thresholds and the 10% live here and nowhere else.
  """

  alias TalesForge.GameCharacter
  alias TalesForge.GameCharacter.Relationships

  @friendly 0.5
  @hostile -0.5

  @doc """
  The `stock` of `seller` with each item at the price that `seller` asks
  the buyer with the slug `buyer` (the character of the sheet). The score is
  read from the seller's fact (`Relationships.score/2`). A seller with no id
  (not read from a row) has the score 0.0; with no seller, the stock keeps
  its prices.
  """
  @spec asked([map()], GameCharacter.t() | nil, String.t() | nil) :: [map()]
  def asked(stock, %GameCharacter{id: seller_id}, buyer) do
    score = Relationships.score(seller_id, Relationships.peer_id(seller_id, buyer))
    Enum.map(stock, &Map.update!(&1, "price_copper", fn p -> of(score, p) end))
  end

  def asked(stock, nil, _buyer), do: stock

  @doc """
  The price in copper that a seller with the score `score` toward the
  buyer asks for an item listed at `listed` copper.

    * score +0.5 or more: 10% off, rounded down to whole copper, and at
      least 1c off when the price is above 1c;
    * score -0.5 or less: 10% on, rounded up to whole copper;
    * else the listed price.

      iex> alias TalesForge.Game.AskingPrice
      iex> Enum.map([0.5, 0.0, -0.5], &AskingPrice.of(&1, 25))
      [23, 25, 28]
      iex> Enum.map([0.5, 0.0, -0.5], &AskingPrice.of(&1, 5))
      [4, 5, 6]
      iex> Enum.map([0.5, -0.5], &AskingPrice.of(&1, 1))
      [1, 2]
  """
  @spec of(number(), integer()) :: integer()
  def of(score, listed) when score >= @friendly and listed > 1,
    do: listed - max(div(listed, 10), 1)

  def of(score, listed) when score <= @hostile, do: listed + div(listed + 9, 10)
  def of(_score, listed), do: listed
end
