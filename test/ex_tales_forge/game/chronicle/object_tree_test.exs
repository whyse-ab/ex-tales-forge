defmodule TalesForge.Game.Chronicle.ObjectTreeTest do
  @moduledoc """
  Issue #990: items live in an object tree. A thing is on the ground of a
  room, in a container, with a person, or gone. Containers are open or
  closed. A seller's stock is in its stock container. No Jev, no LLM.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario

  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts

  # The player (gavin), Brenna and a shelf at the inn. The shelf is open and
  # holds a rope. A closed chest holds a torch. Brenna's stock is 3 stew on
  # the bar counter.
  @world [
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
    %{"fact" => "thing", "id" => "rope", "name" => "rope", "kind" => "item"},
    %{"fact" => "thing", "id" => "torch", "name" => "torch", "kind" => "item"},
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item", "copper_value" => 6},
    %{"fact" => "thing", "id" => "stew", "name" => "stew", "kind" => "item"},
    %{"fact" => "thing", "id" => "shelf", "name" => "shelf", "kind" => "container"},
    %{"fact" => "thing", "id" => "chest", "name" => "chest", "kind" => "container"},
    %{"fact" => "thing", "id" => "bar_counter", "name" => "bar counter", "kind" => "container"},
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
    %{"fact" => "at", "thing" => "shelf", "place" => "inn"},
    %{"fact" => "at", "thing" => "chest", "place" => "inn"},
    %{"fact" => "at", "thing" => "bar_counter", "place" => "inn"},
    %{"fact" => "closed", "thing" => "chest"},
    %{"fact" => "at", "thing" => "rope", "place" => "shelf", "quantity" => 1},
    %{"fact" => "at", "thing" => "torch", "place" => "chest", "quantity" => 1},
    %{"fact" => "at", "thing" => "axe", "place" => "gavin", "quantity" => 1},
    %{"fact" => "at", "thing" => "stew", "place" => "bar_counter", "quantity" => 3},
    %{"fact" => "stock_in", "seller" => "brenna", "container" => "bar_counter"},
    %{"fact" => "purse", "who" => "gavin", "copper" => 50},
    %{"fact" => "purse", "who" => "brenna", "copper" => 50},
    %{"fact" => "price", "seller" => "brenna", "item" => "stew", "copper" => 5},
    %{"fact" => "place", "id" => "inn", "name" => "Inn", "exits" => []}
  ]

  # The holders of each stack of `item` with a quantity above 0.
  defp holders(s, item) do
    s
    |> rows()
    |> Containers.stacks()
    |> Enum.filter(fn {{id, _holder}, q} -> id == item and q > 0 end)
    |> Enum.map(fn {{_id, holder}, _q} -> holder end)
    |> Enum.sort()
  end

  defp old_form?(s) do
    Enum.any?(rows(s), &(&1.payload["fact"] == "at" and &1.payload["place"] == "ground"))
  end

  defp last_booked(s), do: List.last(s.steps).booked

  defp look(s), do: elem(List.last(s.steps).outcome, 1)

  test "an item is in exactly one place after pick up, drop, give, buy and sell" do
    s = new(@world, as: "gavin")
    brenna = id(s, "brenna")

    s = play(s, ["/pick up rope"])
    assert_reply(s, "You pick up the rope from the shelf.")
    assert holders(s, "rope") == ["gavin"]

    s = play(s, ["/drop rope"])
    assert holders(s, "rope") == ["inn"]

    s = play(s, ["/pick up rope", "/give rope to brenna"])
    assert holders(s, "rope") == [brenna]

    s = play(s, ["/buy stew from brenna"])
    assert_reply(s, "for 5 copper")
    assert holders(s, "stew") == ["bar_counter", "gavin"]

    s = play(s, ["/sell axe to brenna"])
    assert_reply(s, "You sell the axe to Brenna for 6 copper.")
    assert holders(s, "axe") == ["bar_counter"]

    refute old_form?(s)
  end

  test "/pick up from an open container here moves the item to the actor" do
    s = new(@world, as: "gavin")
    s = play(s, ["/pick up rope"])
    assert_reply(s, "You pick up the rope from the shelf.")
    assert_holds(s, :actor, [{"rope", 1}])
    assert Facts.quantity(rows(s), "rope", "shelf") == 0
  end

  test "/pick up from a closed container is refused and books nothing" do
    s = new(@world, as: "gavin")
    s = play(s, ["/pick up torch"])
    assert_refused(s, "the chest is closed")
    assert Enum.all?(last_booked(s), &(&1.kind == "chronicle.refusal"))
    assert holders(s, "torch") == ["chest"]
  end

  test "/look gives the room, the people, the ground and the containers, with no contents and no state" do
    s = new(@world, as: "gavin") |> play(["/drop axe", "/look"])
    text = look(s)

    assert text =~ "You are in Inn."
    assert text =~ "People here: a stranger."
    assert text =~ "On the ground: axe."
    assert text =~ "shelf"
    assert text =~ "bar counter"
    assert text =~ "chest"

    for hidden <- ["rope", "stew", "torch", "3", "open", "closed"],
        do: refute(text =~ hidden, hidden)

    assert_no_booking(s)
  end

  test "the GM's visible facts exclude items inside closed containers" do
    s = new(@world, as: "gavin")
    seen = Facts.perceived(rows(s), id(s, "gavin"))

    assert "rope" in seen.items
    assert "stew" in seen.items
    refute "torch" in seen.items
    assert "chest" in seen.containers
    refute "torch" in Facts.perceives(rows(s), id(s, "gavin")).items
  end

  test "at the start of a Tin Valley tale, Brenna's stock is in the bar counter, and a buy keeps its price" do
    s = new(:tin_valley)
    brenna = id(s, "innkeep")
    r = rows(s)

    assert Facts.stock_holder(r, brenna) == "bar_counter"

    assert r |> Facts.stock(brenna) |> Enum.map(&{&1.id, &1.quantity}) |> Enum.sort() ==
             [{"ale_mug", 72}, {"bread_cheese", 12}, {"room_night", 999}, {"stew_bowl", 20}]

    assert r |> Facts.inventory(brenna) |> Enum.map(& &1.id) == ["lockbox_key"]
    assert Containers.holder(r, "bar_counter") == "valley_inn"
    assert Containers.holder(r, "chest") == "valley_inn"
    refute Containers.open?(r, "chest")
    assert Facts.quantity(r, "torch", "chest") == 1

    purse = Facts.purse(r, s.actor)
    s = play(s, ["/buy ale from brenna holt"])
    assert_reply(s, "You buy the Ale from Brenna Holt for 2 copper.")
    assert_stock(s, "innkeep", [{"ale_mug", 71}])
    assert_purse(s, :actor, purse - 2)
    assert_purse(s, "innkeep", 1002)
  end

  # Issue #997: a trader's stock stays the trader's until a player buys it.

  defp pick_up_chips(s, actor) do
    s
    |> rows()
    |> Allowed.allowed(actor)
    |> Enum.find_value([], &(&1.verb == "/pick up" && &1.targets))
  end

  test "/pick up of a seller's stock is refused with a plain reason and moves nothing" do
    s = new(:tin_valley) |> play(["/pick up ale"])

    assert_refused(s, "that is Brenna Holt's; ask Brenna Holt for it")
    assert_stock(s, "innkeep", [{"ale_mug", 72}])
    assert Facts.quantity(rows(s), "ale_mug", s.actor) == 0
  end

  # Brenna serves the ale, and it goes into the player's inventory (#1056).
  test "/buy and an accepted offer move the ale from the bar counter and the coins to Brenna" do
    s = new(:tin_valley)
    purse = Facts.purse(rows(s), s.actor)

    s = play(s, ["/buy ale from brenna holt"])
    assert_reply(s, "You buy the Ale from Brenna Holt for 2 copper.")
    assert Facts.quantity(rows(s), "ale_mug", "bar_counter") == 71
    assert_purse(s, "innkeep", 1002)

    s = play(s, [{"innkeep", "/offer ale"}, "/accept"])
    assert Facts.quantity(rows(s), "ale_mug", "bar_counter") == 70
    assert Facts.quantity(rows(s), "ale_mug", s.actor) == 2
    assert Facts.quantity(rows(s), "ale_mug", "gone") == 0
    assert_purse(s, :actor, purse - 4)
    assert_purse(s, "innkeep", 1004)
  end

  test "/pick up from an open container that another person carries is refused" do
    satchel = [
      %{"fact" => "thing", "id" => "satchel", "name" => "satchel", "kind" => "container"},
      %{"fact" => "thing", "id" => "bread", "name" => "bread", "kind" => "item"},
      %{"fact" => "at", "thing" => "satchel", "place" => "brenna"},
      %{"fact" => "at", "thing" => "bread", "place" => "satchel", "quantity" => 1}
    ]

    s = new(@world ++ satchel, as: "gavin")
    assert "bread" in Facts.perceived(rows(s), "gavin").items

    s = play(s, ["/pick up bread"])
    assert_refused(s, "that is Brenna's; ask Brenna for it")
    assert Facts.quantity(rows(s), "bread", "satchel") == 1
  end

  test "the /pick up chips leave out a seller's stock and what another person carries" do
    satchel = [
      %{"fact" => "thing", "id" => "satchel", "name" => "satchel", "kind" => "container"},
      %{"fact" => "thing", "id" => "bread", "name" => "bread", "kind" => "item"},
      %{"fact" => "at", "thing" => "satchel", "place" => "brenna"},
      %{"fact" => "at", "thing" => "bread", "place" => "satchel", "quantity" => 1}
    ]

    s = new(@world ++ satchel, as: "gavin")
    assert pick_up_chips(s, "gavin") == ["rope"]
    assert pick_up_chips(s, "brenna") == ["rope", "bread"]

    tin = new(:tin_valley)

    refute Enum.any?(
             pick_up_chips(tin, tin.actor),
             &(&1 in ["Ale", "Bowl of Stew", "Bread and Cheese"])
           )
  end

  test "lib has one stock_holder, and the start code names no place" do
    defs =
      for path <- Path.wildcard("lib/**/*.ex"),
          line <- path |> File.read!() |> String.split("\n"),
          line =~ ~r/^\s*def stock_holder\(/,
          do: path

    assert defs == ["lib/ex_tales_forge/game/chronicle/facts.ex"]

    for path <- Path.wildcard("lib/ex_tales_forge/game/chronicle/start/**/*.ex") do
      refute File.read!(path) =~ "valley_inn", path
    end
  end
end
