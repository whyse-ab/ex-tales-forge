defmodule TalesForge.Game.StrangerAppearanceTest do
  @moduledoc """
  Issue #1104: a new Tin Valley game gives each stranger at the Valley Inn
  by appearance, in /look and in the Present panel, and never by name or
  role before a `knows` fact.
  """
  use TalesForge.DataCase, async: false

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import TalesForge.Scenario

  alias TalesForge.Characters.Store
  alias TalesForge.Game
  alias TalesForge.Game.Chronicle.Appearance
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.World.Pack

  doctest Appearance, only: [cue: 1]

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
    pack_npcs = Map.new(Pack.load("tin_valley").npcs, &{&1["id"], &1})

    # Elin, Ness and Aldo are known at start (#1107); the other four are strangers.
    {known, people} =
      Enum.split_with(people, &(&1.slug in ~w(elin_harrow ness_corrow aldo_of_brennick)))

    assert length(known) == 3
    assert length(people) == 4
    for person <- known, do: assert(text =~ person.name, person.slug)

    for person <- people do
      looks = pack_npcs[person.slug]["appearance"]
      cue = pack_npcs[person.slug]["cue"]
      assert is_binary(looks) and looks != "a stranger", person.slug
      assert is_binary(cue) and cue != "", person.slug
      assert text =~ String.trim_trailing(looks, "."), person.slug
      assert strangers[person.slug]["appearance"] == looks
      assert strangers[person.slug]["cue"] == cue
      assert panel[person.slug].name == cue
      assert panel[person.slug].title == looks
      refute text =~ person.name
      refute panel[person.slug].name =~ person.name
      assert panel[person.slug].role == nil

      if role = person.role do
        unless looks =~ role, do: refute(text =~ role, person.slug)
      end
    end

    refute text =~ "a stranger"
    assert panel["innkeep"].name == "Stout woman in a flour-dusted apron"
    assert panel["marit_harrow"].name == "Straight-backed headwoman"
    assert panel["guild_man"].name == "Guild man with a ledger"
  end

  test "Appearance.cue/1 fallback does not chop coordinate-adjective openings on the first comma" do
    assert Appearance.cue(
             "A straight-backed, forceful woman in her sixties with grey hair pinned back, in a grey shawl."
           ) == "A straight-backed, forceful woman in her sixties with grey hair pinned back"

    assert Appearance.cue("Huge, slow-moving, a knotted club and a broken nose set crooked.") ==
             "Huge, slow-moving, a knotted club and a broken nose set crooked"

    assert Appearance.cue("Lean, weathered, a levy coat with the badge cut off, a long knife.") ==
             "Lean, weathered, a levy coat with the badge cut off"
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
    refute Map.has_key?(panel["innkeep"], :title)
  end

  test "a person with a blank appearance shows a stranger in /look and in the Present panel" do
    s =
      new(
        [
          %{"fact" => "thing", "id" => "me", "name" => "Me", "kind" => "person"},
          Appearance.put(
            %{"fact" => "thing", "id" => "ghost", "name" => "Ghost", "kind" => "person"},
            ""
          ),
          %{"fact" => "at", "thing" => "me", "place" => "inn"},
          %{"fact" => "at", "thing" => "ghost", "place" => "inn"}
        ],
        as: "me"
      )

    text = s |> play(["/look"]) |> reply()
    strangers = Game.strangers(s.session)
    [ghost] = Game.present_npcs(%{"present_npcs" => ["ghost"]}, %{}, strangers)

    assert text =~ "a stranger"
    refute text =~ "Ghost"
    assert strangers["ghost"]["appearance"] == "a stranger"
    assert ghost.name == "a stranger"
  end

  test "the Present panel gives a stranger the full appearance as the title" do
    s = new(:tin_valley)
    {world, cast, _people} = inn_people(s)
    panel = Game.present_npcs(world, cast, Game.strangers(s.session))
    innkeep = Enum.find(panel, &(&1.id == "innkeep"))

    html =
      render_component(&TalesForgeWeb.PlayPeople.present_people/1,
        people: panel
      )

    assert html =~
             ~s(title="#{Phoenix.HTML.html_escape(innkeep.title) |> Phoenix.HTML.safe_to_string()}")

    refute html =~ "Brenna Holt"
  end
end
