defmodule TalesForge.World.AdventuresTest do
  use ExUnit.Case, async: true

  alias TalesForge.World.Adventures

  test "lists the two shipped adventures in home order, as the home page showed them" do
    assert Enum.map(Adventures.list(), &{&1.id, &1.title, &1.blurb}) == [
             {"tin_valley", "Swords of Tin Valley",
              "A small mining village on the border of Vallombre is running out of time, money, and men. Someone has to get the ore over the pass before the snow comes."},
             {"crossroads_ledger", "Crossroads Hamlet", "A missing ledger at a roadside inn."}
           ]
  end

  test "reads the character-creation premise apart from the player-facing blurb (#1234)" do
    tin = Adventures.get!("tin_valley")
    crossroads = Adventures.get!("crossroads_ledger")

    assert tin.premise ==
             "You are the last sword that Elin Harrow hired in Ferrow. You travel with her company over the pass to Tin Valley, where the widows work their mine, and you arrive at the Valley Inn on the fourth evening."

    assert crossroads.premise ==
             "The tale begins at The Weary Pilgrim, a roadside tavern in Crossroads Hamlet, where a merchant's ledger has gone missing."

    for adventure <- Adventures.list() do
      assert adventure.premise != adventure.blurb
    end
  end

  test "exposes world and card_image and filters offered adventures by world" do
    {:ok, tin} = Adventures.fetch("tin_valley")
    assert tin.world == "merovingia"
    assert tin.card_image == "/images/prologue/tin_valley/valley_inn_doorway.webp"

    assert Enum.map(Adventures.for_world("merovingia"), & &1.id) == ["tin_valley"]
    assert Adventures.for_world("london_1888") == []
    assert Adventures.for_world("nope") == []
    assert Adventures.for_world(nil) == []
  end

  test "fetch/1 finds a listed adventure and nothing else" do
    assert {:ok, %Adventures{id: "tin_valley", title: "Swords of Tin Valley"}} =
             Adventures.fetch("tin_valley")

    assert Adventures.fetch("generic-demo") == :error
    assert Adventures.fetch("../tin_valley") == :error
    assert Adventures.fetch(nil) == :error
  end

  test "title/1 names a listed adventure and refuses any other id" do
    assert Adventures.title("tin_valley") == "Swords of Tin Valley"
    assert Adventures.title("crossroads_ledger") == "Crossroads Hamlet"
    assert_raise KeyError, fn -> Adventures.title("nope") end
  end

  test "new tales are offered only for the ids in config; the other packs stay listed" do
    assert Enum.map(Adventures.offered(), & &1.id) == ["tin_valley"]
    assert {:ok, _} = Adventures.fetch("tin_valley")
    assert Adventures.fetch("crossroads_ledger") == :error
    assert "crossroads_ledger" in Enum.map(Adventures.list(), & &1.id)
  end

  test "dir/1 refuses anything but a plain pack id" do
    assert Adventures.dir("tin_valley") == Path.join(Adventures.root(), "tin_valley")

    for bad <- ["", "../x", "a/b", "Tin", "a b", nil, :tin_valley] do
      assert_raise ArgumentError, fn -> Adventures.dir(bad) end
    end
  end
end
