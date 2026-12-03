defmodule TalesForge.Game.AdventuresTest do
  use ExUnit.Case, async: true

  alias TalesForge.Game.Adventures

  test "lists the two shipped adventures in home order, as the home page showed them" do
    assert Enum.map(Adventures.list(), &{&1.id, &1.title, &1.blurb}) == [
             {"tin_valley", "Tin Valley", "A mining valley, an orc nest and a guild in a hurry."},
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

  test "an unlisted id falls back to the default adventure" do
    assert Adventures.default_id() == "crossroads_ledger"
    assert Adventures.fetch_or_default("nope").id == "crossroads_ledger"
    assert Adventures.title("tin_valley") == "Tin Valley"
    assert Adventures.title("nope") == "Crossroads Hamlet"
    assert Adventures.title(nil) == "Crossroads Hamlet"
  end

  test "dir/1 refuses anything but a plain pack id" do
    assert Adventures.dir("tin_valley") == Path.join(Adventures.root(), "tin_valley")

    for bad <- ["", "../x", "a/b", "Tin", "a b", nil, :tin_valley] do
      assert_raise ArgumentError, fn -> Adventures.dir(bad) end
    end
  end
end
