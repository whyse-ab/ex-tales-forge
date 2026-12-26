defmodule TalesForge.Game.Chronicle.ExchangeTest do
  # Issue #1291: buy, sell, give, drop and pick up go through one Exchange,
  # and low-inventory and can't-pay refusals name the amounts (#658).
  use ExUnit.Case, async: true

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Exchange
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Talk.Read

  @world [
    %{"fact" => "place", "id" => "inn", "name" => "Inn", "exits" => []},
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
    %{"fact" => "thing", "id" => "stew", "name" => "stew", "kind" => "item"},
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item", "copper_value" => 6},
    %{"fact" => "thing", "id" => "rope", "name" => "rope", "kind" => "item"},
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
    %{"fact" => "thing", "id" => "bar_counter", "name" => "bar counter", "kind" => "container"},
    %{"fact" => "at", "thing" => "bar_counter", "place" => "inn"},
    %{"fact" => "stock_in", "seller" => "brenna", "container" => "bar_counter"},
    %{"fact" => "at", "thing" => "stew", "place" => "bar_counter", "quantity" => 2},
    %{"fact" => "at", "thing" => "axe", "place" => "gavin", "quantity" => 1},
    %{"fact" => "at", "thing" => "rope", "place" => "inn", "quantity" => 1},
    %{"fact" => "purse", "who" => "gavin", "copper" => 40},
    %{"fact" => "purse", "who" => "brenna", "copper" => 20},
    %{"fact" => "price", "seller" => "brenna", "item" => "stew", "copper" => 5}
  ]

  @holders ~w(gavin brenna bar_counter inn gone)

  defp rows(extra \\ []), do: Chronicle.rows(@world ++ extra)

  defp play(rows, actor, input) do
    {:ok, command} = Commands.parse({rows, actor}, input)
    {reply, new} = Commands.run(rows, command)
    {reply, rows ++ new}
  end

  defp totals(rows) do
    coins = Enum.sum(for who <- ~w(gavin brenna), do: Facts.purse(rows, who))

    items =
      for item <- ~w(stew axe rope), into: %{} do
        {item, Enum.sum(for h <- @holders, do: Facts.quantity(rows, item, h))}
      end

    {coins, items}
  end

  test "buying 3 when the seller holds 2 is refused with only 2 left, and nothing moves" do
    start = rows()
    {{:refused, reason}, after_rows} = play(start, "gavin", "/buy 3 stew from brenna")

    assert reason =~ "only 2 left"
    assert totals(after_rows) == totals(start)
    assert Facts.quantity(after_rows, "stew", "bar_counter") == 2
    assert Facts.purse(after_rows, "gavin") == 40
  end

  test "a buyer with 4 copper and a price of 6 copper is refused, naming both amounts" do
    start =
      rows([
        %{"fact" => "price", "seller" => "brenna", "item" => "stew", "copper" => 6},
        %{"fact" => "purse", "who" => "gavin", "copper" => 4}
      ])

    {{:refused, reason}, after_rows} = play(start, "gavin", "/buy stew from brenna")

    assert reason =~ "6 copper"
    assert reason =~ "4 copper"
    assert Facts.purse(after_rows, "gavin") == 4
    assert Facts.quantity(after_rows, "stew", "bar_counter") == 2
  end

  test "accepting an open offer the player can no longer afford is refused, naming both amounts" do
    start = rows()
    {{:ok, _offer}, offered} = play(start, "brenna", "/offer stew")

    # The offer keeps its own price: the player now holds less than that price.
    poor = offered ++ Chronicle.rows([%{"fact" => "purse", "who" => "gavin", "copper" => 3}])

    {{:refused, reason}, after_rows} = play(poor, "gavin", "/accept")

    assert reason =~ "5 copper"
    assert reason =~ "3 copper"
    assert Facts.purse(after_rows, "gavin") == 3
    assert Facts.quantity(after_rows, "stew", "bar_counter") == 2
  end

  test "affordable buy, sell, give, drop and pick up succeed and conserve coins and items" do
    start = rows()
    before = totals(start)

    steps = [
      {"gavin", "/buy stew from brenna"},
      {"gavin", "/sell axe to brenna"},
      {"gavin", "/give stew to brenna"},
      {"gavin", "/pick up rope"},
      {"gavin", "/drop rope"},
      {"gavin", "/give 3 copper to brenna"}
    ]

    Enum.reduce(steps, start, fn {actor, input}, acc ->
      {reply, next} = play(acc, actor, input)
      assert match?({:ok, _line}, reply), "#{input}: #{inspect(reply)}"
      assert totals(next) == before
      next
    end)
  end

  test "feasible?/2 gives structured reasons, and apply/2 moves both sides" do
    start = rows()
    stock = Facts.stock_holder(start, "brenna")

    short = %Exchange{
      holder_a: stock,
      out_a: %{items: %{"stew" => 3}},
      holder_b: "gavin",
      out_b: %{coins: 15}
    }

    assert {:refused, {:low_inventory, ^stock, "stew", 2}} = Exchange.feasible?(start, short)

    poor = rows([%{"fact" => "purse", "who" => "gavin", "copper" => 4}])

    dear = %Exchange{
      holder_a: stock,
      out_a: %{items: %{"stew" => 1}},
      holder_b: "gavin",
      out_b: %{coins: 6}
    }

    assert {:refused, {:cannot_pay, "gavin", 6, 4}} = Exchange.feasible?(poor, dear)

    ok = %Exchange{
      holder_a: stock,
      out_a: %{items: %{"stew" => 1}},
      holder_b: "gavin",
      out_b: %{coins: 5}
    }

    assert :ok = Exchange.feasible?(start, ok)
    {:ok, facts} = Exchange.commit(start, "gavin", ok)
    next = start ++ Chronicle.rows(facts)

    assert Facts.quantity(next, "stew", "gavin") == 1
    assert Facts.quantity(next, "stew", stock) == 1
    assert Facts.purse(next, "gavin") == 35
    assert Facts.purse(next, "brenna") == 25
  end

  test "feasible?/2 refuses two holders in different places" do
    apart = apart_rows()
    stock = Facts.stock_holder(apart, "brenna")

    buy = %Exchange{
      holder_a: stock,
      out_a: %{items: %{"stew" => 1}},
      holder_b: "gavin",
      out_b: %{coins: 5}
    }

    assert {:refused, {:not_together, ^stock, "gavin"}} = Exchange.feasible?(apart, buy)

    give = %Exchange{holder_a: "gavin", out_a: %{items: %{"axe" => 1}}, holder_b: "brenna"}
    assert {:refused, {:not_together, "gavin", "brenna"}} = Exchange.feasible?(apart, give)
  end

  test "feasible?/2 refuses holders in different places when into_b is gone" do
    apart = apart_rows()
    stock = Facts.stock_holder(apart, "brenna")

    room = %Exchange{
      holder_a: stock,
      out_a: %{items: %{"room_night" => 1}},
      holder_b: "gavin",
      out_b: %{coins: 30},
      into_b: "gone"
    }

    assert {:refused, {:not_together, ^stock, "gavin"}} = Exchange.feasible?(apart, room)

    # In the same place, a served room night still goes to "gone".
    together = rows(room_night())
    assert :ok = Exchange.feasible?(together, room)
    {:ok, facts} = Exchange.commit(together, "gavin", room)
    next = together ++ Chronicle.rows(facts)

    assert Facts.quantity(next, "room_night", "gone") == 1
    assert Facts.quantity(next, "room_night", "gavin") == 0
    assert Facts.purse(next, "gavin") == 10
  end

  defp room_night do
    [
      %{
        "fact" => "thing",
        "id" => "room_night",
        "name" => "room for the night",
        "kind" => "item"
      },
      %{"fact" => "at", "thing" => "room_night", "place" => "bar_counter", "quantity" => 999}
    ]
  end

  # Brenna and her stock move to the yard; Gavin stays in the inn.
  defp apart_rows do
    rows(
      room_night() ++
        [
          %{"fact" => "place", "id" => "yard", "name" => "Yard", "exits" => []},
          %{"fact" => "at", "thing" => "brenna", "place" => "yard"},
          %{"fact" => "at", "thing" => "bar_counter", "place" => "yard"}
        ]
    )
  end

  describe "open offers as proposed exchanges (#1292)" do
    defp fact(payload), do: Chronicle.rows([payload])

    defp moved(who, place), do: fact(%{"fact" => "move", "who" => who, "to" => place})

    test "proposing an offer records an open :proposed exchange and moves nothing" do
      start = rows()
      {{:ok, _line}, offered} = play(start, "brenna", "/offer stew")
      [booked] = Enum.drop(offered, length(start))

      assert booked.payload == %{
               "fact" => "offer",
               "status" => "proposed",
               "proposed_by" => "brenna",
               "to" => "gavin",
               "exchange" => %{
                 "holder_a" => "bar_counter",
                 "holder_b" => "gavin",
                 "out_a" => %{"items" => %{"stew" => 1}},
                 "out_b" => %{"coins" => 5}
               }
             }

      assert totals(offered) == totals(start)

      assert %{status: :proposed, proposed_by: "brenna", exchange: %{} = exchange} =
               Offers.open(offered, "gavin")

      assert exchange.out_a == %{items: %{"stew" => 1}}
      assert exchange.out_b == %{coins: 5}
    end

    test "accepting an open offer settles both sides through Exchange and clears the offer" do
      {{:ok, _line}, offered} = play(rows(), "brenna", "/offer stew")
      offer = Offers.open(offered, "gavin")
      {{:ok, line}, accepted} = play(offered, "gavin", "/accept")

      assert line == "You buy the stew from Brenna for 5 copper."
      settled = accepted |> Enum.drop(length(offered) + 1) |> Enum.map(& &1.payload)
      assert settled == Exchange.apply(offered, offer.exchange)

      assert [%{"fact" => "offer", "open" => false} | _] =
               Enum.drop(accepted, length(offered)) |> Enum.map(& &1.payload)

      assert Facts.quantity(accepted, "stew", "gavin") == 1
      assert Facts.purse(accepted, "gavin") == 35
      assert Facts.purse(accepted, "brenna") == 25
      assert Offers.open(accepted, "gavin") == nil
    end

    test "with an open trade offer, saying deal settles the offer" do
      {{:ok, _line}, offered} = play(rows(), "brenna", "/offer stew")

      for words <- ["deal", "I'll take it"] do
        {reply, accepted} = play(offered, "gavin", "/say #{words} to brenna")

        assert match?({:said, _line}, reply), "#{words}: #{inspect(reply)}"

        assert Facts.quantity(accepted, "stew", "gavin") == 1,
               "#{words} leaves the stew with Brenna"

        assert Facts.purse(accepted, "gavin") == 35
        assert Offers.open(accepted, "gavin") == nil
      end

      # A short yes is /accept.
      assert %Command{verb: :accept} = Read.answer(offered, "gavin", "yes")
    end

    test "declining an open offer clears it and moves nothing" do
      start = rows()
      {{:ok, _line}, offered} = play(start, "brenna", "/offer stew")
      {{:ok, _line}, declined} = play(offered, "gavin", "/decline")

      assert Offers.open(declined, "gavin") == nil
      assert totals(declined) == totals(start)
    end

    test "either holder moving to another place clears the offer and moves nothing" do
      start = rows()
      {{:ok, _line}, offered} = play(start, "brenna", "/offer stew")

      for who <- ~w(gavin brenna) do
        left =
          offered ++
            moved(who, "yard") ++ fact(%{"fact" => "at", "thing" => who, "place" => "yard"})

        assert Offers.open(left, "gavin") == nil
        assert totals(left) == totals(start)

        # Coming back does not open the offer again.
        back =
          left ++ moved(who, "inn") ++ fact(%{"fact" => "at", "thing" => who, "place" => "inn"})

        assert Offers.open(back, "gavin") == nil
      end
    end

    test "accepting after the seller no longer holds the item is refused with the stock reason" do
      {{:ok, _line}, offered} = play(rows(), "brenna", "/offer stew")

      gone =
        offered ++
          fact(%{"fact" => "at", "thing" => "stew", "place" => "bar_counter", "quantity" => 0})

      {{:refused, reason}, after_rows} = play(gone, "gavin", "/accept")

      assert reason == "Brenna has no stew"
      assert totals(after_rows) == totals(gone)
      assert Facts.purse(after_rows, "gavin") == 40
    end

    test "accepting after the buyer can no longer pay is refused with the coin reason" do
      {{:ok, _line}, offered} = play(rows(), "brenna", "/offer stew")
      poor = offered ++ fact(%{"fact" => "purse", "who" => "gavin", "copper" => 3})
      offer = Offers.open(poor, "gavin")

      assert {:refused, {:cannot_pay, "gavin", 5, 3}} = Exchange.feasible?(poor, offer.exchange)

      {{:refused, reason}, after_rows} = play(poor, "gavin", "/accept")

      assert reason == "You can't pay 5 copper (you have 3 copper)."
      assert totals(after_rows) == totals(poor)
      assert Facts.purse(after_rows, "gavin") == 3
      assert Facts.quantity(after_rows, "stew", "bar_counter") == 2
      assert Facts.quantity(after_rows, "stew", "gavin") == 0
    end
  end
end
