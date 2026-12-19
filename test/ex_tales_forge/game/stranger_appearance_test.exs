defmodule TalesForge.Game.StrangerAppearanceTest do
  @moduledoc """
  Issue #1104: a new Tin Valley game gives each stranger at the Valley Inn
  by appearance, in /look and in the Present panel, and never by name or
  role before a `knows` fact.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario

  alias TalesForge.Characters.Store
  alias TalesForge.Game
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.World.Pack

  doctest Names, only: [cue: 1]

  defp reply(s), do: elem(TalesForge.Scenario.last(s).outcome, 1)

  defp inn_people(s) do
    world = world(s)
    cast = Store.cast(s.session)
    {world, cast, Enum.map(world["present_npcs"], &cast[&1])}
  end

  test "/look, Game.strangers/1 and the Present panel give each Valley Inn person by appearance" do
    s = new(:tin_valley)
    {world, cast, people} = inn_people(s)
    text = s |> play(["/look"]) |> reply()
    strangers = Game.strangers(s.session)
    panel = Map.new(Game.present_npcs(world, cast, strangers), &{&1.id, &1})
    pack_looks = Map.new(Pack.load("tin_valley").npcs, &{&1["id"], &1["appearance"]})

    assert length(people) == 6

    for person <- people do
      looks = pack_looks[person.slug]
      assert is_binary(looks) and looks != "a stranger", person.slug
      assert text =~ String.trim_trailing(looks, "."), person.slug
      assert strangers[person.slug]["appearance"] == looks
      assert panel[person.slug].name == Names.cue(looks)
      assert panel[person.slug].title == looks
      refute text =~ person.name
      refute panel[person.slug].name =~ person.name
      assert panel[person.slug].role == nil
    end

    refute text =~ "a stranger"
    assert panel["innkeep"].name == "A stout woman in her forties behind the bar"
  end

  test "a known person shows the name in /look, and the name and the role in the Present panel" do
    s = new(:tin_valley)
    brenna = Session.id(s.session, "innkeep")
    s = seed(s, [%{"fact" => "knows", "who" => s.actor, "person" => brenna}])
    {world, cast, _people} = inn_people(s)
    text = s |> play(["/look"]) |> reply()
    panel = Map.new(Game.present_npcs(world, cast, Game.strangers(s.session)), &{&1.id, &1})

    assert text =~ "Brenna Holt"
    refute text =~ "rolled sleeves dusted with flour"
    assert panel["innkeep"].name == "Brenna Holt"
    assert panel["innkeep"].role == "innkeep"
    assert panel["innkeep"].title == nil
  end

  test "a person with a blank appearance shows a stranger" do
    strangers = %{"ghost" => %{"appearance" => "a stranger"}}
    [ghost] = Game.present_npcs(%{"present_npcs" => ["ghost"]}, %{}, strangers)

    assert ghost.name == "a stranger"
    assert Names.cue("  ") == "a stranger"
  end
end
