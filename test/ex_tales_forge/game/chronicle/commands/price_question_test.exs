defmodule TalesForge.Game.Chronicle.Commands.PriceQuestionTest do
  @moduledoc "#989: the pure read of a price question in a `/say` (decision 0053)."
  use ExUnit.Case, async: true

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Commands.PriceQuestion
  alias TalesForge.Game.Chronicle.Commands.TradeBooking
  alias TalesForge.Game.Chronicle.Facts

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
    assert TradeBooking.offer(@rows, {"brenna", "me"}, "stew_bowl") == %{
             "fact" => "offer",
             "status" => "proposed",
             "proposed_by" => "brenna",
             "to" => "me",
             "exchange" => %{
               "holder_a" => "bar_counter",
               "holder_b" => "me",
               "out_a" => %{"items" => %{"stew_bowl" => 1}},
               "out_b" => %{"coins" => 5}
             }
           }

    assert TradeBooking.offer(@rows, {"rusk", "me"}, "ale_mug") == nil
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
    offer = TradeBooking.offer(@rows, {"brenna", "me"}, "room_night")

    assert %{"out_a" => %{"items" => %{"room_night" => 1}}, "out_b" => %{"coins" => 30}} =
             offer["exchange"]
  end

  describe "trade words that are no question (#1138, #983)" do
    # Brask sells a short sword for 60 copper; the player has 1 gold (500 copper).
    @forge Chronicle.rows([
             %{"fact" => "thing", "id" => "me", "name" => "Me", "kind" => "person"},
             %{"fact" => "thing", "id" => "smith", "name" => "Hilde Brask", "kind" => "person"},
             %{
               "fact" => "thing",
               "id" => "short_sword",
               "name" => "Short Sword",
               "kind" => "item"
             },
             %{"fact" => "thing", "id" => "rack", "name" => "rack", "kind" => "container"},
             %{"fact" => "stock_in", "seller" => "smith", "container" => "rack"},
             %{"fact" => "at", "thing" => "short_sword", "place" => "rack", "quantity" => 2},
             %{"fact" => "price", "seller" => "smith", "item" => "short_sword", "copper" => 60},
             %{"fact" => "purse", "who" => "me", "copper" => 500},
             %{"fact" => "purse", "who" => "smith", "copper" => 0}
           ])

    @offer %{
      "fact" => "offer",
      "status" => "proposed",
      "proposed_by" => "smith",
      "to" => "me",
      "exchange" => %{
        "holder_a" => "smith",
        "holder_b" => "me",
        "out_a" => %{"items" => %{"short_sword" => 1}},
        "out_b" => %{"coins" => 60}
      }
    }

    defp said(_rows, words),
      do: %{"fact" => "said", "speaker" => "me", "listener" => "smith", "words" => words}

    defp purse(rows, facts, who),
      do: rows |> Kernel.++(Chronicle.rows(facts)) |> Facts.purse(who)

    test "\"Show me the short sword\" opens the offer at the real price" do
      assert PriceQuestion.reply(@forge, "smith", "Show me the short sword") ==
               {:offer, "short_sword"}

      assert {[%{"exchange" => %{"out_b" => %{"coins" => 60}}}],
              " Hilde Brask offers the Short Sword for 6 silver."} =
               PriceQuestion.book(@forge, said(@forge, "Show me the short sword"))
    end

    test "\"I'll take the short sword\" after the quote settles the offer in copper" do
      rows = @forge ++ Chronicle.rows([@offer])

      assert PriceQuestion.reply(rows, "smith", "I'll take the short sword") ==
               {:buy, "short_sword"}

      {facts, line} = PriceQuestion.book(rows, said(rows, "I'll take the short sword"))
      assert line == " You buy the Short Sword from Hilde Brask for 6 silver."
      assert purse(rows, facts, "me") == 440
      assert purse(rows, facts, "smith") == 60
    end

    test "\"Here's six silver for it\" pays the open offer" do
      rows = @forge ++ Chronicle.rows([@offer])
      assert PriceQuestion.reply(rows, "smith", "Here's six silver for it") == {:pay, 60}

      {facts, line} = PriceQuestion.book(rows, said(rows, "Here's six silver for it"))
      assert line =~ "for 6 silver"
      assert TalesForge.World.money(purse(rows, facts, "me")) == "44 silver"
    end

    test "too few coins for the open offer books nothing" do
      rows = @forge ++ Chronicle.rows([@offer])

      assert {[], " No trade: the price is 6 silver, not 2 silver."} =
               PriceQuestion.book(rows, said(rows, "Here's two silver"))
    end

    test "handing coins with no offer open gives them, in copper" do
      {facts, line} = PriceQuestion.book(@forge, said(@forge, "I hand you a silver"))
      assert line == " You give 1 silver to Hilde Brask."
      assert purse(@forge, facts, "me") == 490
    end

    test "handing coins to a character who sells nothing gives them (#983)" do
      rows =
        @forge ++
          Chronicle.rows([
            %{"fact" => "thing", "id" => "rusk", "name" => "Rusk", "kind" => "person"},
            %{"fact" => "purse", "who" => "rusk", "copper" => 0}
          ])

      assert PriceQuestion.reply(rows, "rusk", "I hand you a silver") == {:pay, 10}

      {facts, line} =
        PriceQuestion.book(rows, %{
          "speaker" => "me",
          "listener" => "rusk",
          "words" => "I hand you a silver"
        })

      assert line == " You give 1 silver to Rusk."
      assert purse(rows, facts, "me") == 490
      assert purse(rows, facts, "rusk") == 10
    end

    test "a payment question books no coins" do
      rows = @forge ++ Chronicle.rows([@offer])
      assert PriceQuestion.reply(rows, "smith", "Can I pay 2 silver for it?") != {:pay, 20}
      {facts, _line} = PriceQuestion.book(rows, said(rows, "Can I pay 2 silver for it?"))
      assert purse(rows, facts, "me") == 500
      assert purse(rows, facts, "smith") == 0
    end

    test "a payment question to a character who sells nothing gives no reply" do
      assert PriceQuestion.reply(@rows, "rusk", "Can I pay 2 silver for it?") == nil
    end

    test "small talk books nothing" do
      assert PriceQuestion.book(@forge, said(@forge, "Fine work, smith.")) == {[], ""}
    end
  end
end
