defmodule TalesForge.CharacterCreation.AdjustmentsTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.{Adjustments, Derive}
  alias TalesForge.CharacterCreation.Derive.Leaned
  alias TalesForge.Game.WorldCanon

  @stats ~w(STR DEX CON INT WIS CHA)
  @base Map.new(~w(STR DEX CON INT WIS CHA), &{&1, 12})

  defp picks(extra) do
    Map.merge(
      %{people: "human", class: "warrior", origin: "miner", name: "Senn", seed_key: "seed-1"},
      extra
    )
  end

  defp sheet(extra) do
    {:ok, sheet, dropped} = Derive.sheet("tin_valley", picks(extra))
    {sheet, dropped}
  end

  describe "swaps" do
    test "a swap moves one point and keeps the total" do
      {base, []} = Adjustments.swaps(@base, {%{}, {3, 18}}, [{:swap, "CHA", "STR"}])
      assert base["CHA"] == 11 and base["STR"] == 13
      assert Enum.sum(Map.values(base)) == Enum.sum(Map.values(@base))
    end

    test "a swap that would put a final stat out of range is dropped; the rest go on" do
      modifiers = %{"STR" => 2}
      at_top = %{@base | "STR" => 16}

      {base, dropped} =
        Adjustments.swaps(at_top, {modifiers, {3, 18}}, [
          {:swap, "CHA", "STR"},
          {:swap, "CHA", "DEX"}
        ])

      assert dropped == [{:swap, "CHA", "STR"}]
      assert base["STR"] == 16 and base["DEX"] == 13 and base["CHA"] == 11
    end

    test "nudges pass through, and a malformed entry is ignored" do
      list = [{:nudge, "openness", :up}, {:swap, "STR", "STR"}, {:swap, "LUCK", "STR"}, :junk]
      assert Adjustments.swaps(@base, {%{}, {3, 18}}, list) == {@base, []}
    end
  end

  describe "nudges" do
    test "a nudge moves a trait one step, within the range" do
      ocean = %{"openness" => 5, "neuroticism" => 1}

      assert Adjustments.nudges(ocean, {1, 10}, [{:nudge, "openness", :up}]) ==
               {%{ocean | "openness" => 6}, []}

      assert Adjustments.nudges(ocean, {1, 10}, [{:nudge, "neuroticism", :down}]) ==
               {ocean, [{:nudge, "neuroticism", :down}]}
    end
  end

  test "without removes only the dropped ones, in order" do
    list = [{:swap, "CHA", "STR"}, {:nudge, "openness", :up}, {:swap, "CHA", "STR"}]

    assert Adjustments.without(list, [{:swap, "CHA", "STR"}]) ==
             [{:nudge, "openness", :up}, {:swap, "CHA", "STR"}]
  end

  describe "through Derive" do
    test "swaps keep the stat total and the points spent; the character stays legal" do
      {plain, []} = sheet(%{})

      {swapped, []} =
        sheet(%{
          adjustments: [{:swap, "CHA", "STR"}, {:swap, "INT", "DEX"}, {:swap, "WIS", "DEX"}]
        })

      assert Enum.sum(Map.values(swapped["stats"])) == Enum.sum(Map.values(plain["stats"]))

      assert Enum.sum(Map.values(swapped["creation"]["base_stats"])) ==
               Enum.sum(Map.values(plain["creation"]["base_stats"]))

      assert swapped["stats"]["STR"] == plain["stats"]["STR"] + 1
      assert swapped["stats"]["DEX"] == plain["stats"]["DEX"] + 2
      assert swapped["stats"]["CHA"] == plain["stats"]["CHA"] - 1
    end

    test "the limits always hold, however many swaps and nudges the player makes" do
      canon = WorldCanon.load("tin_valley")
      {olo, ohi} = Leaned.range()

      many =
        for(_ <- 1..12, do: {:swap, "CHA", "STR"}) ++
          for(_ <- 1..12, do: {:nudge, "openness", :up}) ++
          for(_ <- 1..12, do: {:swap, "STR", "WIS"}) ++
          for(_ <- 1..12, do: {:nudge, "neuroticism", :down})

      for people <- canon.peoples, class <- canon.classes do
        {:ok, plain} =
          Derive.character("tin_valley", picks(%{people: people.id, class: class.id}))

        {:ok, c, dropped} =
          Derive.sheet(
            "tin_valley",
            picks(%{people: people.id, class: class.id, adjustments: many})
          )

        label = "#{people.id}/#{class.id}"
        assert Enum.all?(c["stats"], fn {_s, v} -> v in 3..18 end), label
        assert Enum.all?(c["ocean"], fn {_t, v} -> v in olo..ohi end), label
        assert Enum.sum(Map.values(c["stats"])) == Enum.sum(Map.values(plain["stats"])), label
        assert dropped != [], label
      end
    end

    test "the same tweaks give the same numbers" do
      tweaks = [{:swap, "CHA", "CON"}, {:nudge, "agreeableness", :down}]
      assert sheet(%{adjustments: tweaks}) == sheet(%{adjustments: tweaks})
    end

    test "tweaks survive a re-derive with new leanings while they still hold" do
      tweaks = [{:swap, "CHA", "CON"}, {:nudge, "openness", :up}]

      {before, []} = sheet(%{adjustments: tweaks})

      {after_leaning, []} =
        sheet(%{adjustments: tweaks, leanings: %{"wis" => :strong, "openness" => :lower}})

      {plain_leaning, []} = sheet(%{leanings: %{"wis" => :strong, "openness" => :lower}})

      assert after_leaning["stats"]["CON"] == plain_leaning["stats"]["CON"] + 1
      assert after_leaning["stats"]["CHA"] == plain_leaning["stats"]["CHA"] - 1
      assert after_leaning["ocean"]["openness"] == plain_leaning["ocean"]["openness"] + 1
      assert before["stats"] != after_leaning["stats"]
    end

    test "a re-derive that puts a stat at its ceiling drops only the swaps that no longer fit" do
      {plain, []} = sheet(%{})
      room = 18 - plain["stats"]["STR"]
      tweaks = for _ <- 1..room, do: {:swap, "CHA", "STR"}

      {full, []} = sheet(%{adjustments: tweaks})
      assert full["stats"]["STR"] == 18

      # A strong STR raises the base by two: two of the swaps no longer fit.
      {leaned, dropped} = sheet(%{adjustments: tweaks, leanings: %{"str" => :strong}})
      assert leaned["stats"]["STR"] == 18
      assert length(dropped) == min(2, room)
    end
  end
end
