defmodule TalesForge.CharacterCreation.AdjustmentsTest do
  use ExUnit.Case, async: true

  alias TalesForge.CharacterCreation.{Adjustments, Derive}
  alias TalesForge.CharacterCreation.Adjustments.Net
  alias TalesForge.CharacterCreation.Derive.Leaned
  alias TalesForge.Game.WorldCanon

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

  describe "the net store" do
    test "taps fold into a delta per stat and an offset per trait; a cancelled tap leaves nothing" do
      net =
        Adjustments.new()
        |> Adjustments.add({:swap, "CHA", "STR"})
        |> Adjustments.add({:swap, "CHA", "STR"})
        |> Adjustments.add({:nudge, "openness", :up})

      assert net == %Net{stats: %{"CHA" => -2, "STR" => 2}, ocean: %{"openness" => 1}}

      back =
        net
        |> Adjustments.add({:swap, "STR", "CHA"})
        |> Adjustments.add({:swap, "STR", "CHA"})
        |> Adjustments.add({:nudge, "openness", :down})

      assert back == Adjustments.new()
    end

    test "the store never grows past six stats and five traits, however many taps" do
      stats = ~w(STR DEX CON INT WIS CHA)
      traits = ~w(openness conscientiousness extraversion agreeableness neuroticism)

      taps =
        for i <- 1..500 do
          if rem(i, 3) == 0,
            do: {:nudge, Enum.at(traits, rem(i, 5)), if(rem(i, 2) == 0, do: :up, else: :down)},
            else: {:swap, Enum.at(stats, rem(i, 6)), Enum.at(stats, rem(i + 1 + rem(i, 4), 6))}
        end

      net = Enum.reduce(taps, Adjustments.new(), &Adjustments.add(&2, &1))
      assert Adjustments.size(net) <= 11
      assert net.stats |> Map.values() |> Enum.sum() == 0
      refute 0 in Map.values(net.stats) or 0 in Map.values(net.ocean)
    end

    test "the plain map a slice 6 draft stored becomes the struct, and a struct stays as it is" do
      plain = %{stats: %{"CHA" => -1, "STR" => 1}, ocean: %{}}

      assert %Net{stats: %{"STR" => 1}} = net = Adjustments.new(plain)
      assert Adjustments.new(net) == net
      assert Adjustments.size(plain) == 2
    end

    test "a pre-slice-6 list becomes the net tweaks; malformed entries are ignored" do
      list = [{:swap, "CHA", "STR"}, {:swap, "STR", "STR"}, {:nudge, "openness", :up}, :junk]

      assert Adjustments.new(list) == %Net{
               stats: %{"CHA" => -1, "STR" => 1},
               ocean: %{"openness" => 1}
             }
    end

    test "undo takes one step back out" do
      net = Adjustments.new([{:swap, "CHA", "STR"}, {:swap, "CHA", "STR"}])

      assert Adjustments.undo(net, {:swap, "CHA", "STR"}) ==
               Adjustments.new([{:swap, "CHA", "STR"}])
    end
  end

  describe "swaps" do
    test "a swap moves one point and keeps the total" do
      {base, []} = Adjustments.swaps(@base, {%{}, {3, 18}}, [{:swap, "CHA", "STR"}])
      assert base["CHA"] == 11 and base["STR"] == 13
      assert Enum.sum(Map.values(base)) == Enum.sum(Map.values(@base))
    end

    test "the final stat must stay in range: past it the step is parked with its reason" do
      at_top = %{@base | "STR" => 16}
      net = [{:swap, "CHA", "STR"}, {:swap, "CHA", "DEX"}]

      {base, parked} = Adjustments.swaps(at_top, {%{"STR" => 2}, {3, 18}}, net)

      assert parked == [{{:swap, "CHA", "STR"}, :final_high}]
      assert base["STR"] == 16 and base["DEX"] == 13 and base["CHA"] == 11
    end

    test "the base must stay in range before the race too, even when the final stat would fit" do
      low = %{@base | "CHA" => 3}

      # A +2 race bonus would leave the final CHA at 4, but the base would be 2.
      {base, parked} = Adjustments.swaps(low, {%{"CHA" => 2}, {3, 18}}, [{:swap, "CHA", "STR"}])
      assert parked == [{{:swap, "CHA", "STR"}, :base_low}]
      assert base == low

      # A -2 race penalty: the base may give, the final stat may not.
      five = %{@base | "CHA" => 5}

      {_base, parked} =
        Adjustments.swaps(five, {%{"CHA" => -2}, {3, 18}}, [{:swap, "CHA", "STR"}])

      assert parked == [{{:swap, "CHA", "STR"}, :final_low}]
    end

    test "nudges pass through" do
      assert Adjustments.swaps(@base, {%{}, {3, 18}}, [{:nudge, "openness", :up}]) == {@base, []}
    end
  end

  describe "nudges" do
    test "a nudge moves a trait one step, within the range; past an end it is parked" do
      ocean = %{"openness" => 5, "neuroticism" => 1}

      assert Adjustments.nudges(ocean, {1, 10}, [{:nudge, "openness", :up}]) ==
               {%{ocean | "openness" => 6}, []}

      assert Adjustments.nudges(ocean, {1, 10}, [{:nudge, "neuroticism", :down}]) ==
               {ocean, [{{:nudge, "neuroticism", :down}, :ocean_end}]}
    end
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

        {:ok, c, parked} =
          Derive.sheet(
            "tin_valley",
            picks(%{people: people.id, class: class.id, adjustments: many})
          )

        label = "#{people.id}/#{class.id}"
        assert Enum.all?(c["stats"], fn {_s, v} -> v in 3..18 end), label
        assert Enum.all?(c["ocean"], fn {_t, v} -> v in olo..ohi end), label
        assert Enum.sum(Map.values(c["stats"])) == Enum.sum(Map.values(plain["stats"])), label
        assert parked != [], label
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

    test "a re-derive that puts a stat at its ceiling parks the steps that no longer fit, and a later one brings them back" do
      {plain, []} = sheet(%{})
      room = 18 - plain["stats"]["STR"]
      tweaks = Adjustments.new(for _ <- 1..room, do: {:swap, "CHA", "STR"})

      {full, []} = sheet(%{adjustments: tweaks})
      assert full["stats"]["STR"] == 18

      # A strong STR raises the base by two: two of the steps are parked, not lost.
      {leaned, parked} = sheet(%{adjustments: tweaks, leanings: %{"str" => :strong}})
      assert leaned["stats"]["STR"] == 18
      assert length(parked) == min(2, room)
      assert Enum.all?(parked, &match?({{:swap, "CHA", "STR"}, :final_high}, &1))

      # The leaning goes again: the same net tweaks hold in full.
      assert sheet(%{adjustments: tweaks, leanings: %{}}) == {full, []}
    end
  end
end
