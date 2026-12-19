defmodule TalesForge.Game.Checks.NarrationGuardTradeTest do
  @moduledoc """
  #989 (decision 0053): on a price question to a seller, the narration guard
  keeps the narration to the facts: the open offer's price, or the seller's
  inventory and prices. A told payment or goods handed over are replaced too.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Game.Checks.NarrationGuard

  @stock [
    %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2, "quantity" => 72},
    %{"id" => "stew_bowl", "name" => "Bowl of Stew", "price_copper" => 5, "quantity" => 20}
  ]

  @offer %{seller: "Brenna Holt", offer: %{item: "Ale", copper: 2}, items: []}
  @inventory %{
    seller: "Brenna Holt",
    offer: nil,
    items: [%{item: "Ale", copper: 2}, %{item: "Bowl of Stew", copper: 5}]
  }

  defp facts(trade),
    do: %{
      clarify: nil,
      record: nil,
      balance: 500,
      stock: @stock,
      trader: "Brenna Holt",
      catalogue: TalesForge.Characters.item_catalogue(),
      trade: trade
    }

  test "the offer's price passes" do
    assert NarrationGuard.check(~s(Brenna nods. "Ale is two copper a mug."), facts(@offer)) == []
  end

  test "another price is flagged" do
    assert [%{kind: :price, detail: "four copper"}] =
             NarrationGuard.check(~s(Brenna nods. "Ale is four copper tonight."), facts(@offer))
  end

  test "a told payment is flagged, also with a price word" do
    assert Enum.any?(
             NarrationGuard.check("You pay two copper for the ale.", facts(@offer)),
             &(&1.kind == :coins)
           )
  end

  test "goods handed over are flagged" do
    assert [%{kind: :goods}] =
             NarrationGuard.check("Brenna hands you an ale.", facts(@offer))
  end

  test "with no offer, the inventory's prices pass and another price is flagged" do
    assert NarrationGuard.check(~s("Ale for two copper, stew for five."), facts(@inventory)) == []

    assert [%{kind: :price}] =
             NarrationGuard.check(~s("Stew is three copper."), facts(@inventory))
  end

  test "the replacement says the offer, or the inventory and prices" do
    assert NarrationGuard.replacement(facts(@offer)) == ~s(Brenna Holt says, "Ale, 2 copper.")

    assert NarrationGuard.replacement(facts(@inventory)) ==
             ~s(Brenna Holt says, "I have ale for 2 copper and bowl of stew for 5 copper.")
  end
end
