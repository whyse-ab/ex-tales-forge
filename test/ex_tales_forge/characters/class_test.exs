defmodule TalesForge.Characters.ClassTest do
  @moduledoc """
  The class rename (cleric to priest, wizard to scholar, druid to herbalist)
  and gnome as folklore (`docs/decisions.md`, 2026-12-05): stored old ids and
  stored gnomes keep loading and playing, with no database rewrite.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Characters
  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.{Begin, Conversation, Parts}
  alias TalesForge.Characters.Creation.Parts.Part
  alias TalesForge.Characters.Creation.Read.Aliases
  alias TalesForge.Characters.Defaults
  alias TalesForge.Characters.Drafts.Term
  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Game.WorldCanon

  @adventure "tin_valley"

  test "choosing an old class id stores the new one" do
    for {old, new} <- [{"wizard", "scholar"}, {"cleric", "priest"}, {"druid", "herbalist"}] do
      {:ok, draft} = CC.choose_class(CC.new(@adventure, seed_key: old), old)
      assert draft.class == new
    end
  end

  test "a stored gnome draft with an old class opens, upgraded, and begins" do
    draft = CC.new(@adventure, seed_key: "gnome-1")
    {:ok, draft} = CC.choose_race(draft, "gnome")
    {:ok, draft} = CC.set_name(draft, "Pim Tallow")

    stored = %{
      draft
      | class: "wizard",
        parts: %{"class" => %Part{value: "wizard", set_by: :player, words: "wizard", turn: 1}}
    }

    {:ok, opened} = Term.open(Term.encode(stored), @adventure)

    assert {opened.race, opened.class} == {"gnome", "scholar"}
    assert %Part{value: "scholar", set_by: :player, turn: 1} = opened.parts["class"]

    assert {:ok, sheet} = CC.finalize(opened)
    assert {sheet["race"], sheet["class"]} == {"gnome", "scholar"}
    assert Enum.map(sheet["inventory"], & &1["id"]) -- basics() == ~w(writing_kit lantern)
  end

  test "a stored draft of a gnome druid begins through the page's path as a gnome herbalist" do
    parts =
      Parts.put_all(
        %{},
        [
          {"people", "gnome", nil},
          {"class", "druid", nil},
          {"origin", "miner", nil},
          {"name", "Pim Tallow", nil},
          {"sex", "male", nil}
        ],
        :player
      )

    stored = %{
      CC.new(@adventure, seed_key: "gnome-2")
      | conversation: Conversation.new(@adventure),
        parts: parts
    }

    {:ok, opened} = Term.open(Term.encode(stored), @adventure)
    {:ok, character} = Begin.Character.build(opened)

    assert {character["race"], character["class"]} == {"gnome", "herbalist"}
    assert Enum.map(character["inventory"], & &1["id"]) -- basics() == ~w(herbal_kit poultice)
  end

  test "a stored gnome character with an old class loads with the new class and derives" do
    row = %Characters.Schemas.GameCharacter{
      slug: "pc_pim",
      name: "Pim",
      race: "gnome",
      class: "druid",
      stats: %Characters.Schemas.Stats{int: 14},
      runtime: %{}
    }

    gc = GameCharacter.from_schema(row)
    assert {gc.race, gc.class} == {"gnome", "herbalist"}

    rules = Defaults.rules(@adventure)
    derived = Defaults.derive(%{"race" => "gnome", "class" => gc.class}, rules, 1)
    assert is_map(derived["stats"]) and is_map(derived["ocean"])
  end

  test "no canon offers gnome; a player who names one gets no people" do
    for adventure <- ~w(tin_valley crossroads_ledger) do
      refute "gnome" in Enum.map(WorldCanon.load(adventure).peoples, & &1.id)
    end

    refute "gnome" in Enum.map(CC.options(@adventure).races, & &1.id)
    assert Aliases.read("I want to play a gnome", WorldCanon.load(@adventure)) == []
  end

  test "old class words name the new class; a past cue names the origin" do
    canon = WorldCanon.load(@adventure)

    for {words, id} <- [
          {"wizard", "scholar"},
          {"mage", "scholar"},
          {"cleric", "priest"},
          {"druid", "herbalist"},
          {"scholar", "scholar"},
          {"priest", "priest"},
          {"herbalist", "herbalist"}
        ] do
      assert [{"class", ^id, _}] = Aliases.read("I want to play a #{words}", canon)
    end

    for id <- ~w(priest scholar herbalist) do
      assert [{"origin", ^id, _}] = Aliases.read("I used to be a #{id}", canon)
    end
  end

  test "a new priest, scholar or herbalist starts with no spells" do
    for class <- ~w(priest scholar herbalist) do
      {:ok, draft} = CC.choose_class(CC.new(@adventure, seed_key: class), class)
      {:ok, draft} = CC.set_name(draft, "Ada Brook")
      {:ok, sheet} = CC.finalize(draft)

      refute Map.has_key?(sheet, "spells")
      refute Map.has_key?(sheet["skills"], "spellcasting")
    end
  end

  defp basics, do: ~w(travel_cloak waterskin trail_rations flint_and_steel bedroll)
end
