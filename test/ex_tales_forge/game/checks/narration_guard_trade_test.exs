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
      catalogue: TalesForge.Items.catalogue(),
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
    assert [%{kind: :goods, detail: "ale"}, %{kind: :goods, detail: "hands you"}] =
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

  describe "guard_prices/3 for admin conversations (#1347)" do
    test "a stated price that matches the named offer stays unchanged" do
      line = ~s("Ale for two copper, friend.")
      assert NarrationGuard.guard_prices(line, "Brenna Holt", @stock) == line
    end

    test "a wrong price for a named offer is replaced, also when it matches another item's price" do
      assert NarrationGuard.guard_prices(~s("Ale for 5 copper."), "Brenna Holt", @stock) ==
               ~s(Brenna Holt says, "I have ale for 2 copper.")
    end

    test "a key word of the offer id matches and corrects the price" do
      offers = [%{"id" => "stew_bowl", "name" => "Soup", "price_copper" => 5}]

      assert NarrationGuard.guard_prices("Bowl costs 2 copper.", "Brenna Holt", offers) ==
               ~s(Brenna Holt says, "I have soup for 5 copper.")
    end

    test "coin mentions without a price cue or named offer stay unchanged" do
      passing = "Stew is the only thing worth a copper."
      assert NarrationGuard.guard_prices(passing, "Brenna Holt", @stock) == passing

      split = "Two coppers for this. Stew is warm."
      assert NarrationGuard.guard_prices(split, "Brenna Holt", @stock) == split
    end

    test "payment and handover phrases do not trigger replacement in conversations" do
      line = "Brenna hands you an ale. You pay two copper for the ale."
      assert NarrationGuard.guard_prices(line, "Brenna Holt", @stock) == line
    end

    test "the replacement names the offer's seller, preferring the speaker when both are named" do
      both = [
        %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2, "seller" => "Brenna Holt"},
        %{"id" => "rope_coil", "name" => "Rope", "price_copper" => 10, "seller" => "Garrick"}
      ]

      assert NarrationGuard.guard_prices("Ale costs 5 copper.", "Buyer", both) ==
               ~s(Brenna Holt says, "I have ale for 2 copper.")

      assert NarrationGuard.guard_prices("Ale and rope cost 7 copper.", "Garrick", both) ==
               ~s(Garrick says, "I have rope for 1 silver.")
    end
  end
end
