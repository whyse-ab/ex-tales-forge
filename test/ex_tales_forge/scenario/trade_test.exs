defmodule TalesForge.Scenario.TradeTest do
  @moduledoc "Trade as a script of typed commands (#946). No Jev, no LLM."
  use TalesForge.DataCase, async: true

  import TalesForge.Scenario

  alias TalesForge.AdventureIds, as: Ids

  @keeper Ids.keeper_id()
  @stew Ids.inventory_item_id(@keeper, "Bowl of Stew")
  @cloak hd(Ids.player_item_ids())

  @seed_world [
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{"fact" => "thing", "id" => "hilde", "name" => "Hilde", "kind" => "person"},
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item", "copper_value" => 6},
    %{"fact" => "at", "thing" => "gavin", "place" => "smithy"},
    %{"fact" => "at", "thing" => "hilde", "place" => "smithy"},
    %{"fact" => "at", "thing" => "axe", "place" => "gavin", "quantity" => 1},
    %{"fact" => "purse", "who" => "gavin", "copper" => 10},
    %{"fact" => "purse", "who" => "hilde", "copper" => 100},
    %{"fact" => "buys", "buyer" => "hilde", "items" => ["axe"]}
  ]

  test "on the tin_valley start: look, buy stew from Brenna, and Brenna does not buy" do
    s = new(:tin_valley)

    s = play(s, ["/look"])
    assert_reply(s, "You are in Valley Inn.")
    assert_no_booking(s)
    assert_tick(s, 0)

    s = play(s, ["/buy bowl of stew from brenna holt"])
    assert_reply(s, "You buy the Bowl of Stew from Brenna Holt for 5 copper.")
    # Brenna serves the stew: it goes into the buyer's inventory (#1056).
    assert_booked(s, [
      %{"fact" => "at", "thing" => @stew, "place" => s.actor, "quantity" => 1}
    ])

    assert_stock(s, @keeper, [{@stew, 19}])
    assert_purse(s, :actor, 1095)
    assert_purse(s, @keeper, 1005)
    assert_tick(s, 1)

    s = play(s, ["/sell travel cloak to brenna holt"])
    assert_refused(s, "Brenna Holt does not buy worn green wool travel cloak")
    assert_holds(s, :actor, [{@cloak, 1}])
    assert_purse(s, :actor, 1095)
    assert_tick(s, 1)
  end

  test "on a seed world: a sell goes through, and a buyer with too little coin refuses" do
    s = new(@seed_world, as: "gavin")

    s = play(s, ["/sell axe to hilde"])
    assert_reply(s, "You sell")
    assert_holds(s, "hilde", [{"axe", 1}])
    assert_purse(s, "gavin", 16)
    assert_purse(s, "hilde", 94)
    assert_tick(s, 1)

    s =
      s
      |> play([{"hilde", "/give axe to gavin"}])
      |> seed([%{"fact" => "purse", "who" => "hilde", "copper" => 1}])
      |> play(["/sell axe to hilde"])

    assert_refused(s, "Hilde can't pay 6 copper (Hilde has 1 copper).")
    assert_holds(s, "gavin", [{"axe", 1}])
    assert_purse(s, "gavin", 16)
  end
end
