defmodule TalesForge.World.AdventuresTest do
  use ExUnit.Case, async: true

  alias TalesForge.World.Adventures

  test "lists the two shipped adventures in home order, as the home page showed them" do
    assert Enum.map(Adventures.list(), &{&1.id, &1.title, &1.blurb}) == [
             {"tin_valley", "Tin Valley",
              "A mining valley on the border of Vallombre, and a guild in a hurry."},
             {"crossroads_ledger", "Crossroads Hamlet", "A missing ledger at a roadside inn."}
           ]
  end

  test "fetch/1 finds a listed adventure and nothing else" do
    assert {:ok, %Adventures{id: "tin_valley", title: "Tin Valley"}} =
             Adventures.fetch("tin_valley")

    assert Adventures.fetch("generic-demo") == :error
    assert Adventures.fetch("../tin_valley") == :error
    assert Adventures.fetch(nil) == :error
  end

  test "title/1 names a listed adventure and refuses any other id" do
    assert Adventures.title("tin_valley") == "Tin Valley"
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
