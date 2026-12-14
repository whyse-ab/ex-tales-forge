defmodule TalesForge.Items.FeasibilityTest do
  use ExUnit.Case, async: true
  doctest TalesForge.Items.Feasibility

  alias TalesForge.Items.Feasibility

  @fixture "test/fixtures/inventory_feasibility/empty_innkeep.json"

  test "every seed NPC has the goods that its occupation needs" do
    failures = Feasibility.seed_failures()

    assert failures == [],
           "add the missing goods (priv/characters/items.json) to the stock:\n" <>
             Enum.map_join(failures, "\n", &Feasibility.describe/1)
  end

  test "the check reads seed NPC files" do
    files = Feasibility.seed_files()
    assert Enum.any?(files, &String.ends_with?(&1, "npcs/worried_merchant.json"))
    assert Enum.any?(files, &String.ends_with?(&1, "tin_valley/npcs/innkeep.json"))
  end

  test "every item id in the rules is in the catalogue" do
    assert Feasibility.unknown_item_ids(Feasibility.rules(), Feasibility.catalogue_ids()) == []
  end

  test "every group in the rules has a definition" do
    assert Feasibility.unknown_groups(Feasibility.rules()) == []
  end

  test "an innkeep without food or drink fails and names the file and the missing groups" do
    npc = @fixture |> File.read!() |> Jason.decode!()

    failures =
      Feasibility.check([{@fixture, npc}], Feasibility.rules(), Feasibility.catalogue_ids())

    assert [%{file: @fixture, missing: "group food"}, %{file: @fixture, missing: "group drink"}] =
             failures

    assert Feasibility.describe(hd(failures)) =~
             "#{@fixture}: empty_innkeep (innkeep) needs at least one item of group food"
  end

  test "an occupation with no rule passes" do
    npc = %{"id" => "rusk", "derive" => %{"occupation" => "soldier"}, "stock" => []}
    assert Feasibility.check([{"rusk.json", npc}], Feasibility.rules(), []) == []
  end

  test "an any_of rule passes with one of its items" do
    rules = %{"groups" => %{}, "occupations" => %{"cook" => [%{"any_of" => ["stew_bowl"]}]}}

    npc = %{
      "id" => "cook",
      "derive" => %{"occupation" => "cook"},
      "stock" => [%{"id" => "stew_bowl"}]
    }

    assert Feasibility.check([{"cook.json", npc}], rules, ["stew_bowl"]) == []
  end
end
