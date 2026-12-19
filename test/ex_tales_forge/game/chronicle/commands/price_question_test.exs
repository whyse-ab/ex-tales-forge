defmodule TalesForge.Game.Chronicle.Commands.PriceQuestionTest do
  @moduledoc "#989: the pure read of a price question in a `/say` (decision 0053)."
  use ExUnit.Case, async: true

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Commands.PriceQuestion

  # Brenna sells ale, stew and a room for the night, and has a price for bread but no bread. Rusk sells nothing.
  @rows Chronicle.rows([
          %{"fact" => "thing", "id" => "me", "name" => "Me", "kind" => "person"},
          %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
          %{"fact" => "thing", "id" => "rusk", "name" => "Rusk", "kind" => "person"},
          %{"fact" => "thing", "id" => "ale_mug", "name" => "Ale", "kind" => "item"},
          %{"fact" => "thing", "id" => "stew_bowl", "name" => "Bowl of Stew", "kind" => "item"},
          %{
            "fact" => "thing",
            "id" => "bread_cheese",
            "name" => "Bread and Cheese",
            "kind" => "item"
          },
          %{
            "fact" => "thing",
            "id" => "bar_counter",
            "name" => "bar counter",
            "kind" => "container"
          },
          %{"fact" => "stock_in", "seller" => "brenna", "container" => "bar_counter"},
          %{"fact" => "at", "thing" => "ale_mug", "place" => "bar_counter", "quantity" => 9},
          %{"fact" => "at", "thing" => "stew_bowl", "place" => "bar_counter", "quantity" => 3},
          %{"fact" => "at", "thing" => "bread_cheese", "place" => "gone"},
          %{
            "fact" => "thing",
            "id" => "room_night",
            "name" => "Room and Bed",
            "kind" => "item"
          },
          %{"fact" => "at", "thing" => "room_night", "place" => "bar_counter", "quantity" => 999},
          %{"fact" => "price", "seller" => "brenna", "item" => "ale_mug", "copper" => 2},
          %{"fact" => "price", "seller" => "brenna", "item" => "stew_bowl", "copper" => 5},
          %{"fact" => "price", "seller" => "brenna", "item" => "bread_cheese", "copper" => 2},
          %{"fact" => "price", "seller" => "brenna", "item" => "room_night", "copper" => 30}
        ])

  for words <- [
        "what does ale cost?",
        "How much for an ale?",
        "Ale?",
        "what's the price of your ales"
      ] do
    test "#{inspect(words)} to Brenna asks the price of ale" do
      assert PriceQuestion.reply(@rows, "brenna", unquote(words)) == {:offer, "ale_mug"}
    end
  end

  test "a short word of the item name names it: \"stew\" is the Bowl of Stew" do
    assert PriceQuestion.reply(@rows, "brenna", "any stew left?") == {:offer, "stew_bowl"}
  end

  for words <- ["any bread?", "what do you sell?", "ale or stew?", "What's on the menu?"] do
    test "#{inspect(words)} names no single item: Brenna tells her inventory" do
      assert PriceQuestion.reply(@rows, "brenna", unquote(words)) == :inventory
    end
  end

  for words <- ["Hello", "Ale is good here.", "Is the road safe?"] do
    test "#{inspect(words)} is no price question" do
      assert PriceQuestion.reply(@rows, "brenna", unquote(words)) == nil
    end
  end

  test "a person who sells nothing gives no reply" do
    assert PriceQuestion.reply(@rows, "rusk", "what does ale cost?") == nil
  end

  test "the offer is for one item, from the seller to the speaker, at the stock price" do
    assert PriceQuestion.offer(@rows, {"brenna", "me"}, "stew_bowl") == %{
             "fact" => "offer",
             "seller" => "brenna",
             "to" => "me",
             "item" => "stew_bowl",
             "quantity" => 1,
             "copper" => 5
           }

    assert PriceQuestion.offer(@rows, {"rusk", "me"}, "ale_mug") == nil
  end

  # Issue #985: the innkeep lets a room for the night, so a room or a bed is a ware.
  for words <- [
        "How much is a room for the night?",
        "how much for a bed?",
        "What does a room cost?",
        "a room?"
      ] do
    test "#{inspect(words)} to Brenna asks the price of a room" do
      assert PriceQuestion.reply(@rows, "brenna", unquote(words)) == {:offer, "room_night"}
    end
  end

  test "the room offer is at the stock price, 30 copper" do
    assert %{"item" => "room_night", "copper" => 30} =
             PriceQuestion.offer(@rows, {"brenna", "me"}, "room_night")
  end
end
