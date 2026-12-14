defmodule TalesForge.Characters.Creation.Derive.LeanedTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.Derive
  alias TalesForge.Characters.Creation.Derive.Leaned
  alias TalesForge.World.Adventures.Canon

  @stats ~w(STR DEX CON INT WIS CHA)
  @traits ~w(openness conscientiousness extraversion agreeableness neuroticism)

  # Leanings that push each way, including the most a reply can hold after the cap.
  @leaning_sets [
    %{},
    %{"str" => :strong, "con" => :strong, "int" => :weak, "cha" => :weak},
    %{"dex" => :strong, "wis" => :strong},
    %{"str" => :weak, "dex" => :weak},
    Map.new(@traits, &{&1, :higher}),
    Map.new(@traits, &{&1, :lower})
  ]

  defp picks(people, class, origin, leanings, seed \\ "seed-1") do
    %{
      people: people,
      class: class,
      origin: origin,
      name: "Senn",
      seed_key: seed,
      leanings: leanings
    }
  end

  defp character(people, class, origin, leanings, seed \\ "seed-1") do
    {:ok, c} = Derive.character("tin_valley", picks(people, class, origin, leanings, seed))
    c
  end

  test "the same ids, leanings and seed give the same numbers" do
    leanings = %{"str" => :strong, "cha" => :weak, "openness" => :higher}

    a = character("dwarf", "warrior", "miner", leanings)
    b = character("dwarf", "warrior", "miner", leanings)

    assert a == b
    assert a["stats"] != character("dwarf", "warrior", "miner", %{})["stats"]
  end

  test "the limits always hold, for every people and class and each set of leanings" do
    canon = Canon.load("tin_valley")
    rules = CC.rules("tin_valley")
    %{"budget" => budget, "min" => lo, "max" => hi} = rules["creation"]["point_buy"]
    {olo, ohi} = Leaned.range()

    for people <- canon.peoples,
        class <- canon.classes,
        origin <- Enum.take(canon.origins, 2),
        leanings <- @leaning_sets do
      label = "#{people.id}/#{class.id}/#{origin.id} #{inspect(leanings)}"

      assert {:ok, c} =
               Derive.character("tin_valley", picks(people.id, class.id, origin.id, leanings)),
             label

      base = c["creation"]["base_stats"]
      assert Enum.sum(Map.values(base)) <= budget, label
      assert Enum.all?(c["stats"], fn {_s, v} -> v in lo..hi end), label
      assert Enum.all?(c["ocean"], fn {_t, v} -> v in olo..ohi end), label
      assert map_size(c["skills"]) >= 5, label
    end
  end

  test "a strong stat is higher and a weak one lower than without leanings" do
    plain = character("human", "none", "miner", %{})["stats"]
    leaned = character("human", "none", "miner", %{"wis" => :strong, "str" => :weak})["stats"]

    assert leaned["WIS"] > plain["WIS"]
    assert leaned["STR"] < plain["STR"]
  end

  test "over the budget, a strong stat is the last to come down" do
    # Warrior: 12 + STR 2 + CON 1 is already the whole budget of 75.
    base = Map.new(@stats, &{&1, 12}) |> Map.merge(%{"STR" => 14, "CON" => 13})

    leaned = Leaned.base(base, %{"str" => :strong, "dex" => :strong}, {75, 3, 18})

    assert Enum.sum(Map.values(leaned)) == 75
    assert leaned["STR"] == 16 and leaned["DEX"] == 14
  end

  test "under the budget the points stay unspent: the budget is a maximum" do
    base = Map.new(@stats, &{&1, 12})
    leaned = Leaned.base(base, %{"str" => :weak}, {75, 3, 18})
    assert leaned["STR"] == 10 and Enum.sum(Map.values(leaned)) == 70
  end

  test "higher and lower move OCEAN two points, within the range" do
    plain = character("halfling", "thief", "thief", %{})["ocean"]

    leaned =
      character("halfling", "thief", "thief", %{"openness" => :higher, "extraversion" => :lower})[
        "ocean"
      ]

    {lo, hi} = Leaned.range()
    assert leaned["openness"] == min(plain["openness"] + 2, hi)
    assert leaned["extraversion"] == max(plain["extraversion"] - 2, lo)
    assert leaned["agreeableness"] == plain["agreeableness"]

    assert Leaned.ocean(%{"openness" => 10, "neuroticism" => 1}, %{
             "openness" => :higher,
             "neuroticism" => :lower
           }) == %{"openness" => 10, "neuroticism" => 1}
  end

  test "no leanings give exactly the character of before (the picks without the key)" do
    with_key = character("elf", "ranger", "hunter", %{})

    {:ok, without} =
      Derive.character("tin_valley", %{
        people: "elf",
        class: "ranger",
        origin: "hunter",
        name: "Senn",
        seed_key: "seed-1"
      })

    assert with_key == without
  end
end
