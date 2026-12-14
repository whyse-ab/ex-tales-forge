defmodule TalesForge.Game.Trade.BundleTest do
  use ExUnit.Case, async: true

  alias TalesForge.Game.Trade.Bundle
  alias TalesForge.Game.Trade.Inventory

  doctest Bundle
  alias TalesForge.Game.Actions.SingleAction

  @stock [
    %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2},
    %{"id" => "stew_bowl", "name" => "Bowl of Stew", "price_copper" => 5},
    %{"id" => "bread_cheese", "name" => "Bread and Cheese", "price_copper" => 2}
  ]
  @action %SingleAction{action_type: :buy, target: "innkeep", parameters: %{"price_copper" => 5}}

  defp named(text, stock \\ @stock),
    do: Bundle.named(@action, %{"innkeep" => %{runtime: %{}, inventory: stock}}, text)

  test "two items named by their names are a bundle; stale price and item words are dropped" do
    assert %SingleAction{parameters: params} = named("the stew and the bread and cheese")
    assert params == %{"items" => ["stew_bowl", "bread_cheese"], "npc_id" => "innkeep"}
  end

  test "once one item is named, another word of a name names its item: the real Gorim T2" do
    t2 = "how about both the stew and the bread? I smile - my stomach says there is room for both"
    assert %SingleAction{parameters: %{"items" => ["stew_bowl", "bread_cheese"]}} = named(t2)

    assert %SingleAction{parameters: %{"items" => ["ale_mug", "bread_cheese"]}} =
             named("cheese and ale")
  end

  test "such a word alone, or beside no named item, names nothing" do
    assert named("a loaf of bread") == nil
    assert named("a bowl of soup and some bread") == nil
    assert named("bread") == nil
  end

  test "a question about one item and a statement about another buys the other" do
    line = "How about the stew? I buy the bread."
    assert %SingleAction{parameters: %{"item_id" => "bread_cheese"} = params} = named(line)
    refute Map.has_key?(params, "items")
    refute Bundle.asked?(line, @stock)
    assert Bundle.asked?("How about the stew? And the bread?", @stock)
  end

  test "the last word of a name names its item" do
    assert %SingleAction{parameters: %{"items" => ["ale_mug", "stew_bowl"]}} =
             named("an ale and a stew")
  end

  test "'or' makes the pick-one options, never a bundle" do
    assert %SingleAction{parameters: %{"options" => ["stew_bowl", "bread_cheese"]} = params} =
             named("the stew or the bread")

    refute Map.has_key?(params, "items")
  end

  test "one match, no match, or words in quotes is no bundle" do
    assert named("just the stew") == nil
    assert named(~s(I buy the stew and say "the ale and the cheese")) == nil
    assert named(nil) == nil
  end

  test "a last word that two items share names neither" do
    stock = [
      %{"id" => "a", "name" => "Mug of Ale"},
      %{"id" => "b", "name" => "Pale Ale"} | tl(@stock)
    ]

    assert named("the ale and the stew", stock) == nil
  end

  test "an accepted offer's items stay as they are" do
    action = %{@action | parameters: %{"items" => ["ale_mug"]}}
    assert Bundle.named(action, %{"innkeep" => @stock}, "the stew and the cheese") == nil
  end

  test "offer_fields gives a bundle its stock prices and sum, leaving out an unstocked item" do
    assert {:ok, [price: 7, items: [%{"price" => 5}, %{"price" => 2}]]} =
             Bundle.offer_fields(@stock, ["stew_bowl", "ale_mug"])

    assert {:ok, [item: %{"id" => "stew_bowl"}, price: 5]} =
             Bundle.offer_fields(@stock, ["stew_bowl", "pie"])

    assert Bundle.offer_fields(@stock, ["pie"]) == :error
  end

  describe "quoted orders (#831)" do
    # Brenna's stock on prod (session c99e15c0): 72 ale at 2c, 20 stew at 5c.
    @brenna [
      %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2, "quantity" => 72},
      %{"id" => "stew_bowl", "name" => "Bowl of Stew", "price_copper" => 5, "quantity" => 20}
    ]

    test "an order said in quotes gives the same bundle as the unquoted line" do
      said = ~s("I will have both the ale and the stew please")
      plain = "I will have both the ale and the stew please"

      assert %SingleAction{parameters: %{"items" => ["ale_mug", "stew_bowl"]}} =
               quoted = named(said, @brenna)

      assert quoted == named(plain, @brenna)
      refute Bundle.asked?(said, @brenna)
    end

    test "a line that only reports speech stays talk" do
      line = ~s(I say "keep the ale")
      assert named(line, @brenna) == nil
      assert Inventory.item_named(line, @brenna) == nil
    end

    test "unquoted words win: the stew is bought, not the quoted ale" do
      line = ~s(I buy the stew and say "keep the ale")
      assert named(line, @brenna) == nil
      assert Inventory.item_named(line, @brenna) == "stew_bowl"
    end
  end
end
