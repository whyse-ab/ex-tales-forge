defmodule TalesForge.Characters.Creation.AdjustmentsTest do
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Creation.{Adjustments, Derive}
  alias TalesForge.Characters.Creation.Adjustments.Net
  alias TalesForge.Characters.Creation.Derive.Leaned
  alias TalesForge.World.Adventures.Canon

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
        |> Adjustments.add({:raise, "STR"})
        |> Adjustments.add({:raise, "STR"})
        |> Adjustments.add({:lower, "CHA"})
        |> Adjustments.add({:nudge, "openness", :up})

      assert net == %Net{stats: %{"CHA" => -1, "STR" => 2}, ocean: %{"openness" => 1}}

      back =
        net
        |> Adjustments.add({:lower, "STR"})
        |> Adjustments.add({:lower, "STR"})
        |> Adjustments.add({:raise, "CHA"})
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
            else: {if(rem(i, 7) < 3, do: :raise, else: :lower), Enum.at(stats, rem(i, 6))}
        end

      net = Enum.reduce(taps, Adjustments.new(), &Adjustments.add(&2, &1))
      assert Adjustments.size(net) <= 11
      refute 0 in Map.values(net.stats) or 0 in Map.values(net.ocean)
    end

    test "the plain map a slice 6 draft stored becomes the struct, and a struct stays as it is" do
      plain = %{stats: %{"CHA" => -1, "STR" => 1}, ocean: %{}}

      assert %Net{stats: %{"STR" => 1}} = net = Adjustments.new(plain)
      assert Adjustments.new(net) == net
      assert Adjustments.size(plain) == 2
    end

    test "an old swap is folded on read only: a lower and a raise; malformed entries are ignored" do
      list = [{:swap, "CHA", "STR"}, {:swap, "STR", "STR"}, {:nudge, "openness", :up}, :junk]

      assert Adjustments.new(list) == %Net{
               stats: %{"CHA" => -1, "STR" => 1},
               ocean: %{"openness" => 1}
             }

      # Nothing writes a swap any more: it is not a tap.
      assert Adjustments.add(Adjustments.new(), {:swap, "CHA", "STR"}) == Adjustments.new()
    end

    test "undo takes one step back out" do
      net = Adjustments.new([{:raise, "STR"}, {:raise, "STR"}])

      assert Adjustments.undo(net, {:raise, "STR"}) == Adjustments.new([{:raise, "STR"}])

      assert Adjustments.undo(net, {:lower, "STR"}) ==
               Adjustments.new(for _ <- 1..3, do: {:raise, "STR"})
    end
  end

  describe "stats" do
    @limits {%{}, {3, 18}, 75}
    @spent Map.new(~w(STR DEX CON INT WIS CHA), &{&1, 12})

    test "a lower frees a point and a raise spends it" do
      {base, []} = Adjustments.stats(@spent, @limits, [{:lower, "CHA"}, {:raise, "STR"}])
      assert base["CHA"] == 11 and base["STR"] == 13
    end

    test "all lowers go first, so a net that moved a point still holds at a full budget" do
      full = %{@spent | "STR" => 15}
      assert Enum.sum(Map.values(full)) == 75

      net = Adjustments.new([{:raise, "DEX"}, {:lower, "STR"}])
      {base, parked} = Adjustments.stats(full, @limits, net)
      assert parked == []
      assert base["DEX"] == 13 and base["STR"] == 14
    end

    test "a raise with no point left is parked with the budget as its reason" do
      full = %{@spent | "STR" => 15}
      {base, parked} = Adjustments.stats(full, @limits, [{:raise, "DEX"}])
      assert base == full
      assert parked == [{{:raise, "DEX"}, :budget}]
    end

    test "the final stat must stay in range: past it the step is parked with its reason" do
      at_top = %{@spent | "STR" => 16}

      {base, parked} =
        Adjustments.stats(at_top, {%{"STR" => 2}, {3, 18}, 99}, [{:raise, "STR"}, {:raise, "DEX"}])

      assert parked == [{{:raise, "STR"}, :final_high}]
      assert base["STR"] == 16 and base["DEX"] == 13
    end

    test "the base must stay in range before the race too, even when the final stat would fit" do
      low = %{@spent | "CHA" => 3}

      # A +2 race bonus would leave the final CHA at 4, but the base would be 2.
      {base, parked} = Adjustments.stats(low, {%{"CHA" => 2}, {3, 18}, 75}, [{:lower, "CHA"}])
      assert parked == [{{:lower, "CHA"}, :base_low}]
      assert base == low

      # A -2 race penalty: the base may give, the final stat may not.
      five = %{@spent | "CHA" => 5}
      {_base, parked} = Adjustments.stats(five, {%{"CHA" => -2}, {3, 18}, 75}, [{:lower, "CHA"}])
      assert parked == [{{:lower, "CHA"}, :final_low}]

      # A base at 18 may not rise, whatever the race penalty.
      top = %{@spent | "STR" => 18}
      {_base, parked} = Adjustments.stats(top, {%{"STR" => -2}, {3, 18}, 99}, [{:raise, "STR"}])
      assert parked == [{{:raise, "STR"}, :base_high}]
    end

    test "blocked/3 says why one step does not hold, or nil" do
      full = %{@spent | "STR" => 15}

      assert Adjustments.Steps.blocked({:raise, "DEX"}, full, @limits) == :budget
      assert Adjustments.Steps.blocked({:raise, "DEX"}, @spent, @limits) == nil
      assert Adjustments.Steps.blocked({:lower, "DEX"}, full, @limits) == nil

      assert Adjustments.Steps.blocked({:lower, "STR"}, %{@spent | "STR" => 3}, @limits) ==
               :base_low
    end

    test "nudges pass through" do
      assert Adjustments.stats(@spent, @limits, [{:nudge, "openness", :up}]) == {@spent, []}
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
    defp spent(sheet), do: sheet["creation"]["base_stats"] |> Map.values() |> Enum.sum()

    test "a lower frees a point and a raise spends it; the character stays legal" do
      {plain, []} = sheet(%{})

      {tweaked, []} =
        sheet(%{
          adjustments: [{:lower, "CHA"}, {:lower, "INT"}, {:raise, "STR"}, {:raise, "DEX"}]
        })

      assert spent(tweaked) == spent(plain)
      assert tweaked["stats"]["STR"] == plain["stats"]["STR"] + 1
      assert tweaked["stats"]["DEX"] == plain["stats"]["DEX"] + 1
      assert tweaked["stats"]["CHA"] == plain["stats"]["CHA"] - 1
      assert tweaked["stats"]["INT"] == plain["stats"]["INT"] - 1
    end

    test "points left: the budget less the base stats, and why each + and - holds or not" do
      {plain, []} = sheet(%{})
      budget = Derive.budget("tin_valley", picks(%{}))
      assert budget.left == 75 - spent(plain)

      lowered = Derive.budget("tin_valley", picks(%{adjustments: [{:lower, "CHA"}]}))
      assert lowered.left == budget.left + 1
      assert lowered.raise["STR"] == nil

      none_left = Derive.budget("tin_valley", picks(%{adjustments: [{:raise, "STR"}]}))
      assert none_left.left == max(budget.left - 1, 0) or budget.left == 0
      assert Map.keys(budget.raise) |> Enum.sort() == ~w(CHA CON DEX INT STR WIS)
    end

    test "the limits always hold, however many raises, lowers and nudges the player makes" do
      canon = Canon.load("tin_valley")
      {olo, ohi} = Leaned.range()

      many =
        for(_ <- 1..12, do: {:raise, "STR"}) ++
          for(_ <- 1..12, do: {:nudge, "openness", :up}) ++
          for(_ <- 1..12, do: {:lower, "WIS"}) ++
          for(_ <- 1..12, do: {:raise, "CHA"}) ++
          for(_ <- 1..12, do: {:nudge, "neuroticism", :down})

      for people <- canon.peoples, class <- canon.classes do
        {:ok, c, parked} =
          Derive.sheet(
            "tin_valley",
            picks(%{people: people.id, class: class.id, adjustments: many})
          )

        label = "#{people.id}/#{class.id}"
        assert Enum.all?(c["stats"], fn {_s, v} -> v in 3..18 end), label
        assert Enum.all?(c["creation"]["base_stats"], fn {_s, v} -> v in 3..18 end), label
        assert Enum.all?(c["ocean"], fn {_t, v} -> v in olo..ohi end), label
        assert spent(c) <= 75, label
        assert parked != [], label
      end
    end

    test "the same tweaks give the same numbers" do
      tweaks = [{:lower, "CHA"}, {:raise, "CON"}, {:nudge, "agreeableness", :down}]
      assert sheet(%{adjustments: tweaks}) == sheet(%{adjustments: tweaks})
    end

    test "an old swap draft reads as a lower and a raise: the same numbers" do
      assert sheet(%{adjustments: [{:swap, "CHA", "CON"}]}) ==
               sheet(%{adjustments: [{:lower, "CHA"}, {:raise, "CON"}]})
    end

    test "tweaks survive a re-derive with new leanings while they still hold" do
      tweaks = [{:lower, "CHA"}, {:raise, "CON"}, {:nudge, "openness", :up}]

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

      tweaks =
        Adjustments.new(
          for(_ <- 1..room, do: {:lower, "CHA"}) ++ for(_ <- 1..room, do: {:raise, "STR"})
        )

      {full, []} = sheet(%{adjustments: tweaks})
      assert full["stats"]["STR"] == 18

      # A strong STR raises the base by two: two of the raises are parked, not lost.
      {leaned, parked} = sheet(%{adjustments: tweaks, leanings: %{"str" => :strong}})
      assert leaned["stats"]["STR"] == 18
      assert length(parked) == min(2, room)

      assert Enum.all?(
               parked,
               &match?({{:raise, "STR"}, reason} when reason in [:final_high, :base_high], &1)
             )

      # The leaning goes again: the same net tweaks hold in full.
      assert sheet(%{adjustments: tweaks, leanings: %{}}) == {full, []}
    end
  end
end
