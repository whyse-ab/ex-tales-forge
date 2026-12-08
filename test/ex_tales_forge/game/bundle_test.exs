defmodule TalesForge.Game.BundleTest do
  use ExUnit.Case, async: true

  alias TalesForge.Game.Bundle
  alias TalesForge.Game.Schemas.SingleAction

  @stock [
    %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2},
    %{"id" => "stew_bowl", "name" => "Bowl of Stew", "price_copper" => 5},
    %{"id" => "bread_cheese", "name" => "Bread and Cheese", "price_copper" => 2}
  ]
  @action %SingleAction{action_type: :buy, target: "innkeep", parameters: %{"price_copper" => 5}}

  defp named(text, stock \\ @stock), do: Bundle.named(@action, %{"innkeep" => stock}, text)

  test "two items named by their names are a bundle; stale price and item words are dropped" do
    assert %SingleAction{parameters: params} = named("the stew and the bread and cheese")
    assert params == %{"items" => ["stew_bowl", "bread_cheese"], "npc_id" => "innkeep"}
  end

  test "the last word of a name names its item" do
    assert %SingleAction{parameters: %{"items" => ["ale_mug", "stew_bowl"]}} =
             named("an ale and a stew")
  end

  test "'or' makes the pick-one options, never a bundle" do
    assert %SingleAction{parameters: %{"options" => ["stew_bowl", "bread_cheese"]} = params} =
             named("the stew or the cheese")

    refute Map.has_key?(params, "items")
  end

  test "one match, no match, or words in quotes is no bundle" do
    assert named("just the stew") == nil
    assert named("a loaf of bread") == nil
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

  test "priced gives each item its stock price and the sum, or an error for an unstocked item" do
    assert {:ok, [%{"price" => 5}, %{"price" => 2}], 7} =
             Bundle.priced(@stock, ["stew_bowl", "ale_mug"])

    assert Bundle.priced(@stock, ["stew_bowl", "pie"]) == :error
  end
end
