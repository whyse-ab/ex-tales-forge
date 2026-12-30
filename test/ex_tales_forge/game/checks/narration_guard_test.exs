defmodule TalesForge.Game.Checks.NarrationGuardTest do
  @moduledoc """
  #833: the fail-closed narration check. The Gavin prose is the one issue #833
  quotes for turns 2 and 3 of prod session c99e15c0; the Gorim prose is the
  recorded narration of turn 3 of prod session c716026a.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Game.Checks.NarrationGuard

  @gavin_stock [
    %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2, "quantity" => 72},
    %{"id" => "stew_bowl", "name" => "Bowl of Stew", "price_copper" => 5, "quantity" => 20}
  ]

  @record %{"coins" => %{"delta_copper" => 0}, "items" => %{"gained" => [], "lost" => []}}

  @clarify %{
    "candidates" => ["Ale (2c)", "Bowl of Stew (5c)"],
    "npc_id" => "innkeep",
    "npc" => "Brenna Holt",
    "style" => "helpful"
  }

  @gavin2 ~s(Brenna smiles. "Both the ale and the stew? I could do bread and cheese instead, if you'd rather.")
  @gavin3 ~s(Brenna nods. "That'll be three copper total, and I'll have your eight silver and ninety-seven copper back." She counts coins onto the counter and serves the stew.)

  defp facts(extra \\ %{}) do
    Map.merge(
      %{
        clarify: @clarify,
        record: @record,
        balance: 500,
        stock: @gavin_stock,
        trader: nil,
        catalogue: TalesForge.Items.catalogue()
      },
      extra
    )
  end

  defp gorim3 do
    "test/fixtures/turn_replay/gorim_c716026a.json"
    |> File.read!()
    |> Jason.decode!()
    |> Map.fetch!("turns")
    |> Enum.find(&(&1["turn"] == 3))
    |> Map.fetch!("recorded_narrative")
  end

  test "Gavin turn 2 prose is flagged: bread and cheese instead" do
    found = NarrationGuard.check(@gavin2, facts())
    assert Enum.any?(found, &(&1.kind == :goods and &1.detail == "bread and cheese"))
  end

  test "Gavin turn 3 prose is flagged: coin amounts and the payment" do
    found = NarrationGuard.check(@gavin3, facts())
    details = Enum.map(found, & &1.detail)
    assert "three copper" in details
    assert "eight silver and ninety-seven copper" in details
  end

  test "Gorim c716026a turn 3 prose is flagged" do
    stock = @gavin_stock ++ [%{"id" => "bread_cheese", "name" => "Bread and Cheese"}]
    assert NarrationGuard.check(gorim3(), facts(%{stock: stock})) != []
  end

  test "a clarify narration that only asks passes" do
    assert NarrationGuard.check("Both the ale and the stew?", facts()) == []
  end

  test "a price in number words is read as an amount" do
    assert [
             %{kind: :coins, detail: "thirty copper"},
             %{kind: :coins, detail: "hands you thirty copper"}
           ] = NarrationGuard.check("She hands you thirty copper back.", facts())

    assert [%{kind: :coins}] = NarrationGuard.check("Your change is 30 copper.", facts())
  end

  test "the correct player balance in words is not flagged" do
    assert NarrationGuard.check("You have 1 gold, no silver, no copper.", facts()) == []
    assert NarrationGuard.check("Your purse holds 1 gold.", facts()) == []
  end

  test "3 silver and thirty copper are the same balance of 30 copper" do
    assert NarrationGuard.check("You have 3 silver.", facts(%{balance: 30})) == []
    assert NarrationGuard.check("You have thirty copper.", facts(%{balance: 30})) == []
    assert [%{kind: :coins}] = NarrationGuard.check("You have 3 silver.", facts(%{balance: 31}))
  end

  test "a wrong player balance is flagged" do
    assert [%{kind: :coins}] =
             NarrationGuard.check("You have 2 gold, 10 silver, no copper.", facts())
  end

  test "an NPC price or offer is not flagged" do
    assert NarrationGuard.check(~s("Ale's two copper and the stew's five."), facts()) == []

    assert NarrationGuard.check(
             ~s("Stew's still bubbling, three copper more, or bread and cheese for two."),
             facts(%{
               stock: @gavin_stock ++ [%{"id" => "bread_cheese", "name" => "Bread and Cheese"}]
             })
           ) == []
  end

  test "the check does not apply to a booked trade" do
    booked = %{"coins" => %{"delta_copper" => -7}, "items" => %{"gained" => [], "lost" => []}}
    refute NarrationGuard.applies?(nil, booked)
    assert NarrationGuard.check(@gavin3, facts(%{clarify: nil, record: booked})) == []
    assert NarrationGuard.applies?(nil, @record)
  end

  test "the replacement line has only stock items and stock prices" do
    line = NarrationGuard.replacement(facts())
    assert line == ~s(Brenna Holt asks, "The ale for 2 copper, or the bowl of stew for 5 copper?")
    refute line =~ "bread"
  end

  test "the replacement line leaves out a candidate that is not in stock" do
    clarify = Map.put(@clarify, "candidates", ["Ale (2c)", "Bread and Cheese (2c)"])
    assert NarrationGuard.replacement(facts(%{clarify: clarify})) =~ "ale for 2 copper"
    refute NarrationGuard.replacement(facts(%{clarify: clarify})) =~ "bread"
  end

  test "a price of 30 copper is said as 3 silver" do
    stock = [%{"id" => "room", "name" => "Room", "price_copper" => 30}]
    clarify = Map.put(@clarify, "candidates", ["Room (30c)"])

    assert NarrationGuard.replacement(facts(%{clarify: clarify, stock: stock})) ==
             ~s(Brenna Holt asks, "Do you mean the room for 3 silver?")
  end

  test "with no candidates the replacement is a neutral line with no amounts or goods" do
    assert NarrationGuard.replacement(facts(%{clarify: nil, trader: "Brenna Holt"})) ==
             "Brenna Holt waits, and asks what you mean."

    clarify = Map.put(@clarify, "candidates", ["buy Bowl of Stew", "pay Brenna Holt"])
    line = NarrationGuard.replacement(facts(%{clarify: clarify}))
    assert line == "Brenna Holt waits, and asks what you mean."
    refute line =~ ~r/\d|stew|ale/i
  end

  test "brusque replacement uses terse in-character wording, not Speak plainly" do
    clarify = Map.put(@clarify, "style", "brusque")
    line = NarrationGuard.replacement(facts(%{clarify: clarify, trader: "Hilde Brask"}))
    assert line == ~s(Hilde Brask asks shortly, "What is it you want?")
    refute line =~ ~r/speak plainly/i
  end

  test "with no trader the narrator asks, and no line names a trader" do
    line = NarrationGuard.replacement(facts(%{clarify: nil}))
    assert line == "The moment passes. What do you want to do?"
    refute line =~ ~r/trader/i
  end

  test "a question that names an item and a count of coins with no amount are not flagged" do
    assert NarrationGuard.check(~s("Did you bring your rope?" she asks.), facts()) == []
    text = "She counts the tables, comes back, and sets two copper on the shelf."
    assert NarrationGuard.check(text, facts()) == []
  end

  test "the coin-change line is one line" do
    alias TalesForge.Game.CoinLine

    assert CoinLine.text(%{
             "coins" => %{"delta_copper" => -30},
             "items" => %{"gained" => [%{"name" => "Room"}], "lost" => []}
           }) == "−3 silver (room)"

    assert CoinLine.text(%{"coins" => %{"delta_copper" => 0}}) == nil
  end

  # #983: prose that hands coins over on a turn that booked no coins.
  for prose <- [
        ~s("Two ales, then," Caldern says, pocketing the coin.),
        "Rusk takes your silver and waves you through.",
        "Brenna slides the coin across the counter.",
        "Cobb drops the copper into his apron."
      ] do
    test "#{inspect(prose)} by a trader is flagged when delta_copper is 0" do
      assert [%{kind: :coins} | _] =
               NarrationGuard.check(unquote(prose), facts(%{clarify: nil, trader: "Brenna Holt"}))
    end
  end

  test "handover prose on a turn that booked the coins is not flagged" do
    booked = %{"coins" => %{"delta_copper" => -4}, "items" => %{"gained" => [], "lost" => []}}

    assert NarrationGuard.check(
             ~s(Caldern says, pocketing the coin.),
             facts(%{clarify: nil, record: booked})
           ) ==
             []
  end

  describe "#1170: a character who is not a trader" do
    @tip ~s(Caldern nods. "The silver you gave me buys you this much: ask your question.")

    test "a reply that tells of a tip paid before passes unchanged" do
      assert NarrationGuard.check(@tip, facts(%{clarify: nil, trader: nil, stock: []})) == []
    end

    test "Gentry's Mine workings turns: Caldern answers" do
      prose =
        ~s(Caldern Voss pockets the coin you slid across. "The deep drift? Ask the foreman who set the fire.")

      assert NarrationGuard.check(prose, facts(%{clarify: nil, trader: nil, stock: []})) == []
    end

    test "a trader who tells of an unpaid sale is still guarded" do
      assert [_ | _] =
               NarrationGuard.check(@gavin3, facts(%{clarify: nil, trader: "Brenna Holt"}))
    end

    test "a trader who offers goods that are not in stock is still guarded" do
      found = NarrationGuard.check(@gavin2, facts(%{clarify: nil, trader: "Brenna Holt"}))
      assert Enum.any?(found, &(&1.kind == :goods))
    end
  end

  describe "#1364: narration grounded in the facts of the turn" do
    setup do
      keeper = TalesForge.AdventureIds.keeper_id()

      other =
        Enum.find(TalesForge.AdventureIds.character_ids(), fn id ->
          List.wrap(TalesForge.AdventureIds.character(id)["stock"]) == []
        end)

      stock = TalesForge.AdventureIds.character(keeper)["stock"]
      item = Enum.find(stock, &(is_integer(&1["price_copper"]) and &1["price_copper"] > 0))

      %{
        name: String.downcase(item["name"]),
        price: TalesForge.World.money(item["price_copper"]),
        speech:
          facts(%{
            clarify: nil,
            trader: nil,
            speaker: other,
            character: true,
            chronicle_changed: false,
            stock: stock
          })
      }
    end

    for prose <- [
          "The keeper swept the copper into her apron.",
          "The keeper pocketed the coins.",
          "The keeper handed over the silver.",
          "You took five copper.",
          "The keeper scooped up your coins."
        ] do
      test "flags unbooked coins from any character: #{prose}", %{speech: speech} do
        assert Enum.any?(NarrationGuard.check(unquote(prose), speech), &(&1.kind == :coins))
      end
    end

    for prose <- [
          "The keeper served the {item}.",
          "The keeper pours you the {item}.",
          "The keeper handed over the {item}.",
          "You picked up the {item}.",
          "You ate the {item}.",
          "You drink the {item}.",
          "The keeper dropped the {item}.",
          "The {item} was served.",
          "The keeper set the {item} in front of you."
        ] do
      test "flags an unbooked item, also from stock: #{prose}", %{speech: speech, name: name} do
        text = String.replace(unquote(prose), "{item}", name)
        assert [_ | _] = NarrationGuard.check(text, speech)
      end

      test "allows the item on a booked exchange: #{prose}", %{speech: speech, name: name} do
        text = String.replace(unquote(prose), "{item}", name)
        assert NarrationGuard.check(text, %{speech | chronicle_changed: true}) == []
      end
    end

    for prose <- [
          ~s("The {item} is {price}."),
          ~s("Would you like the {item}?"),
          ~s("I can serve you the {item} for {price}."),
          "The keeper did not take the coins.",
          "The keeper takes a breath and looks at the {item}.",
          ~s("If you pay, I will serve the {item}."),
          ~s(Caldern nods. "The silver you gave me buys you this much: ask your question.")
        ] do
      test "allows words that narrate no transfer: #{prose}",
           %{speech: speech, name: name, price: price} do
        text =
          unquote(prose) |> String.replace("{price}", price) |> String.replace("{item}", name)

        assert NarrationGuard.check(text, speech) == []
      end
    end
  end
end
