defmodule TalesForge.CharacterCreation.DeriveTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.{Derive, Draft}
  alias TalesForge.Game.WorldCanon

  @stats ~w(STR DEX CON INT WIS CHA)

  defp picks(people, class, origin, extra \\ %{}) do
    Map.merge(
      %{people: people, class: class, origin: origin, name: "Senn", seed_key: "seed-1"},
      extra
    )
  end

  # The old draft rules are the oracle: the same race, class, origin, base
  # stats, race picks and skill levels must pass `CharacterCreation.validate/1`.
  defp oracle(adventure, character) do
    creation = character["creation"]

    draft = %Draft{
      adventure_id: adventure,
      seed_key: creation["seed_key"],
      name: character["name"],
      race: character["race"],
      class: character["class"],
      occupation: creation["occupation"],
      base_stats: creation["base_stats"],
      race_picks: creation["race_picks"],
      skills: creation["skill_choices"]
    }

    {draft, CC.validate(draft)}
  end

  for adventure <- ~w(tin_valley crossroads_ledger) do
    describe "every canon combination of #{adventure}" do
      test "is a legal character by the old rules" do
        canon = WorldCanon.load(unquote(adventure))

        for people <- canon.peoples, class <- canon.classes, origin <- canon.origins do
          assert {:ok, character} =
                   Derive.character(unquote(adventure), picks(people.id, class.id, origin.id)),
                 "#{people.id}/#{class.id}/#{origin.id} is not legal"

          {draft, validation} = oracle(unquote(adventure), character)

          assert validation == :ok,
                 "#{people.id}/#{class.id}/#{origin.id}: #{inspect(validation)}"

          assert character["stats"] == CC.final_stats(draft)
          assert character["skills"] == CC.skill_levels(draft)
          assert CC.points_spent(draft) <= 75
          assert CC.skill_points_left(draft) >= 0
        end
      end
    end
  end

  test "stats are 3 to 18, skills are at least five and within the signature rules" do
    {:ok, c} = Derive.character("tin_valley", picks("human", "warrior", "soldier"))

    assert Map.keys(c["stats"]) |> Enum.sort() == Enum.sort(@stats)
    assert Enum.all?(c["stats"], fn {_stat, value} -> value in 3..18 end)
    assert map_size(c["skills"]) >= 5
    assert Enum.count(c["skills"], fn {_skill, level} -> level > 25 end) <= 2
    assert Enum.all?(c["skills"], fn {_skill, level} -> level in 1..35 end)
  end

  test "the sheet has the shape play needs: ocean, levers, wounds, kit, id" do
    {:ok, c} = Derive.character("tin_valley", picks("elf", "ranger", "hunter"))

    assert c["id"] == "pc_senn"
    assert c["name"] == "Senn"
    assert c["race"] == "elf" and c["class"] == "ranger"

    assert Map.keys(c["ocean"]) |> Enum.sort() ==
             ~w(agreeableness conscientiousness extraversion neuroticism openness)

    assert is_map(c["maslow"]) or is_binary(c["maslow"]) or is_integer(c["maslow"])
    assert is_integer(c["wound_max"]) and c["wound_max"] > 0
    assert c["wounds"] == 0 and c["inventory"] != []
    assert c["creation"]["occupation"] == "hunter"
  end

  test "the class leans the stats and the race changes them" do
    {:ok, warrior} = Derive.character("tin_valley", picks("human", "warrior", "soldier"))
    {:ok, scholar} = Derive.character("tin_valley", picks("human", "scholar", "scholar"))
    {:ok, dwarf} = Derive.character("tin_valley", picks("dwarf", "warrior", "soldier"))

    assert warrior["stats"]["STR"] > scholar["stats"]["STR"]
    assert scholar["stats"]["INT"] > warrior["stats"]["INT"]
    assert dwarf["stats"]["CON"] > warrior["stats"]["CON"]
  end

  test "a human puts the race bonus on the two highest base stats" do
    {:ok, c} = Derive.character("tin_valley", picks("human", "warrior", "soldier"))
    picks = c["creation"]["race_picks"]
    base = c["creation"]["base_stats"]

    assert length(picks) == 2
    top_two = base |> Map.values() |> Enum.sort(:desc) |> Enum.take(2)
    assert picks |> Enum.map(&base[&1]) |> Enum.sort(:desc) == top_two
  end

  test "the same picks and seed give the same character; the seed varies the ocean only" do
    {:ok, a} = Derive.character("tin_valley", picks("human", "thief", "thief"))
    {:ok, b} = Derive.character("tin_valley", picks("human", "thief", "thief"))

    {:ok, other} =
      Derive.character("tin_valley", picks("human", "thief", "thief", %{seed_key: "seed-2"}))

    assert a == b
    assert other["stats"] == a["stats"] and other["skills"] == a["skills"]
  end

  test "the origin gives its free skills" do
    {:ok, miner} = Derive.character("tin_valley", picks("human", "none", "miner"))
    {:ok, scholar} = Derive.character("tin_valley", picks("human", "none", "scholar"))

    assert miner["skills"] != scholar["skills"]
    assert miner["creation"]["occupation"] == "miner"
  end

  test "the name is trimmed, squeezed and cut to the rules' length" do
    {:ok, c} =
      Derive.character(
        "tin_valley",
        picks("human", "none", "miner", %{name: "  Senn   of  the Adit "})
      )

    assert c["name"] == "Senn of the Adit"

    long = String.duplicate("a", 80)
    {:ok, c} = Derive.character("tin_valley", picks("human", "none", "miner", %{name: long}))
    assert String.length(c["name"]) == 40
  end

  test "no name is an error, not a nameless character" do
    assert {:error, errors} =
             Derive.character("tin_valley", picks("human", "none", "miner", %{name: "  "}))

    assert {:name, "type a name"} in errors
  end

  test "an id that is not in the rules is refused before anything is built" do
    assert {:error, [{:unknown_id, "people", "orc"}]} =
             Derive.character("tin_valley", picks("orc", "none", "miner"))

    assert {:error, [{:unknown_id, "class", "bard"}]} =
             Derive.character("tin_valley", picks("human", "bard", "miner"))

    assert {:error, [{:unknown_id, "origin", "king"}]} =
             Derive.character("tin_valley", picks("human", "none", "king"))
  end
end
