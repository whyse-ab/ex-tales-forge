defmodule TalesForge.Characters.MindRollTest do
  @moduledoc """
  #1244 (decision 0116): the social roll of a turn reaches the pure mind
  step and shifts strategy, mood or trust. A won roll never gives confess.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Characters.Mind

  @aldo "priv/adventures/tin_valley/npcs/aldo_of_brennick.json"
  @witness_ids @aldo
               |> then(&Path.join(File.cwd!(), &1))
               |> File.read!()
               |> Jason.decode!()
               |> Map.fetch!("postures")
               |> hd()
               |> get_in(["when", "witnesses_present"])
  @public_witness [hd(@witness_ids)]

  @pins ["wagon_pin", "water_gate_pin"]

  setup_all do
    %{aldo: File.cwd!() |> Path.join(@aldo) |> File.read!() |> Jason.decode!()}
  end

  defp state(definition, opts) do
    %{
      definition: definition,
      trust: Keyword.get(opts, :trust, 0.0),
      mood: Keyword.get(opts, :mood, "calm"),
      runtime: Keyword.get(opts, :runtime, %{}),
      turn_number: Keyword.get(opts, :turn_number, 1)
    }
  end

  defp roll(skill, outcome), do: %{skill: skill, outcome: outcome}

  # Private confrontation at low trust: Aldo starts on deny.
  defp deny_move(extra), do: Map.merge(%{items: @pins, witnesses: [], turn_number: 1}, extra)

  # Public confrontation at low trust: Aldo starts on deflect.
  defp deflect_move(extra),
    do: Map.merge(%{items: @pins, witnesses: @public_witness, turn_number: 1}, extra)

  describe "rolls that do not count" do
    test "a nil roll, a non-social skill and outcome none give the step without a roll", %{
      aldo: aldo
    } do
      move = deny_move(%{})
      {plain, _} = Mind.step(state(aldo, []), move)

      for other <- [
            nil,
            roll("insight", "success"),
            roll("etiquette", "failure"),
            roll("stealth", "success"),
            roll("intimidation", "none")
          ] do
        {deltas, strategy} = Mind.step(state(aldo, []), Map.put(move, :roll, other))
        assert deltas == plain
        assert strategy == plain.strategy
      end

      assert plain.roll == nil
    end
  end

  describe "intimidation" do
    test "success on deny steps up to obfuscate and the mood moves to tense", %{aldo: aldo} do
      {plain, "deny"} = Mind.step(state(aldo, []), deny_move(%{}))

      {d, strategy} =
        Mind.step(state(aldo, []), deny_move(%{roll: roll("intimidation", "success")}))

      assert strategy == "obfuscate"
      assert d.strategy == "obfuscate"
      assert d.mood in ["tense", "cornered"]
      assert d.trust == plain.trust
      assert d.roll == roll("intimidation", "success")
    end

    test "success on deflect steps up to stall", %{aldo: aldo} do
      {_, "deflect"} = Mind.step(state(aldo, []), deflect_move(%{}))

      {d, strategy} =
        Mind.step(state(aldo, []), deflect_move(%{roll: roll("intimidation", "success")}))

      assert strategy == "stall"
      assert d.mood in ["tense", "cornered"]
    end

    test "success never raises trust, even on a polite turn", %{aldo: aldo} do
      move = %{command: :say, turn_number: 1, roll: roll("intimidation", "success")}
      {plain, _} = Mind.step(state(aldo, []), Map.delete(move, :roll))
      assert plain.trust > 0.0

      {d, _} = Mind.step(state(aldo, []), move)
      assert d.trust == 0.0
    end

    test "partial success moves the mood one step toward tense and keeps the strategy", %{
      aldo: aldo
    } do
      {plain, strategy0} = Mind.step(state(aldo, []), deny_move(%{}))

      {d, strategy} =
        Mind.step(state(aldo, []), deny_move(%{roll: roll("intimidation", "partial_success")}))

      assert strategy == strategy0
      assert plain.mood == "tense"
      assert d.mood == "tense"

      calm = %{command: :say, turn_number: 1}
      {c0, _} = Mind.step(state(aldo, []), calm)

      {c1, _} =
        Mind.step(state(aldo, []), Map.put(calm, :roll, roll("intimidation", "partial_success")))

      assert c0.mood in ["calm", "warm"]
      assert c1.mood == "guarded"
      assert c1.strategy == c0.strategy
    end

    test "failure hardens the strategy and drops trust by an extra 0.05", %{aldo: aldo} do
      {plain, "deny"} = Mind.step(state(aldo, []), deny_move(%{}))

      {d, strategy} =
        Mind.step(state(aldo, []), deny_move(%{roll: roll("intimidation", "failure")}))

      assert strategy == "obfuscate"
      assert_in_delta d.trust, plain.trust - 0.05, 0.0001
    end

    test "failure at the top rung stays at the top rung", %{aldo: aldo} do
      runtime = %{
        "strategy" => "threaten_quietly",
        "mind_pressure" => 3,
        "posture" => "confronted_privately_guarded"
      }

      {d, strategy} =
        Mind.step(
          state(aldo, runtime: runtime),
          deny_move(%{roll: roll("intimidation", "failure")})
        )

      assert strategy in ["threaten_quietly", "leave"]
      assert d.strategy == strategy
    end
  end

  describe "persuasion" do
    test "success softens to test and raises trust by 0.05", %{aldo: aldo} do
      {plain, "deny"} = Mind.step(state(aldo, []), deny_move(%{}))

      {d, strategy} =
        Mind.step(state(aldo, []), deny_move(%{roll: roll("persuasion", "success")}))

      assert strategy == "test"
      assert_in_delta d.trust, plain.trust + 0.05, 0.0001
    end

    test "success becomes bargain when the last strategy was bargain", %{aldo: aldo} do
      runtime = %{"strategy" => "bargain"}

      {_, strategy} =
        Mind.step(
          state(aldo, runtime: runtime),
          deny_move(%{roll: roll("persuasion", "success")})
        )

      assert strategy == "bargain"
    end

    test "success becomes bargain on a bargain posture", %{aldo: aldo} do
      move = deny_move(%{roll: roll("persuasion", "success")})
      {d, strategy} = Mind.step(state(aldo, trust: 0.6), move)
      assert d.posture_id == "confronted_privately_trusted"
      assert strategy == "bargain"
    end

    test "partial success softens the strategy and gives no trust rise", %{aldo: aldo} do
      {plain, _} = Mind.step(state(aldo, []), deny_move(%{}))

      {d, strategy} =
        Mind.step(state(aldo, []), deny_move(%{roll: roll("persuasion", "partial_success")}))

      assert strategy == "test"
      assert d.trust == plain.trust
    end

    test "failure hardens and drops trust by an extra 0.05", %{aldo: aldo} do
      {plain, _} = Mind.step(state(aldo, []), deny_move(%{}))

      {d, strategy} =
        Mind.step(state(aldo, []), deny_move(%{roll: roll("persuasion", "failure")}))

      assert strategy == "obfuscate"
      assert_in_delta d.trust, plain.trust - 0.05, 0.0001
    end

    test "trust stays inside -1.0..1.0", %{aldo: aldo} do
      {d, _} =
        Mind.step(state(aldo, trust: 1.0), %{
          command: :say,
          turn_number: 1,
          roll: roll("persuasion", "success")
        })

      assert d.trust == 1.0

      {d, _} =
        Mind.step(state(aldo, trust: -1.0), deny_move(%{roll: roll("persuasion", "failure")}))

      assert d.trust == -1.0
    end
  end

  describe "deception" do
    test "success moves like pressure: one rung up and the mood toward tense", %{aldo: aldo} do
      {d, strategy} = Mind.step(state(aldo, []), deny_move(%{roll: roll("deception", "success")}))
      assert strategy == "obfuscate"
      assert d.mood in ["tense", "cornered"]
    end

    test "partial success moves the mood toward tense and keeps the strategy", %{aldo: aldo} do
      {plain, s0} = Mind.step(state(aldo, []), deny_move(%{}))

      {d, strategy} =
        Mind.step(state(aldo, []), deny_move(%{roll: roll("deception", "partial_success")}))

      assert strategy == s0
      assert d.mood == plain.mood
    end

    test "failure is caught: the stance hardens and trust drops by an extra 0.05", %{aldo: aldo} do
      {plain, _} = Mind.step(state(aldo, []), deny_move(%{}))
      {d, strategy} = Mind.step(state(aldo, []), deny_move(%{roll: roll("deception", "failure")}))
      assert strategy == "obfuscate"
      assert_in_delta d.trust, plain.trust - 0.05, 0.0001
    end
  end

  describe "blink and idempotence" do
    test "a successful intimidation changes deny and deflect on that turn, once per turn number",
         %{
           aldo: aldo
         } do
      for {move, start, blink} <- [
            {deny_move(%{}), "deny", "obfuscate"},
            {deflect_move(%{}), "deflect", "stall"}
          ] do
        move = Map.put(move, :roll, roll("intimidation", "success"))
        {first, strategy} = Mind.step(state(aldo, []), move)
        assert strategy != start
        assert strategy == blink

        runtime = %{"mind_turn" => 1, "posture" => first.posture_id, "strategy" => first.strategy}

        {second, again} =
          Mind.step(state(aldo, trust: first.trust, mood: first.mood, runtime: runtime), move)

        assert second.changed? == false
        assert again == blink
        assert second.trust == first.trust
        assert second.roll == roll("intimidation", "success")
      end
    end
  end

  describe "secret guard" do
    test "a successful intimidation or persuasion never gives confess unless the posture starts on confess",
         %{aldo: aldo} do
      scenes = [
        {0.0, deny_move(%{})},
        {0.4, deny_move(%{})},
        {0.0, deflect_move(%{})},
        {0.7, deflect_move(%{})},
        {0.0, %{command: :say, turn_number: 1}},
        {0.7, %{turn_number: 1}}
      ]

      for {trust, move} <- scenes, skill <- ~w(intimidation persuasion deception) do
        {d, strategy} =
          Mind.step(state(aldo, trust: trust), Map.put(move, :roll, roll(skill, "success")))

        refute strategy == "confess", "#{skill} at trust #{trust} gave confess"
        refute d.strategy == "confess"
      end
    end

    test "a posture that starts on confess keeps confess", %{aldo: aldo} do
      move = deflect_move(%{})
      {_, "confess"} = Mind.step(state(aldo, trust: 0.9), move)

      for skill <- ~w(intimidation persuasion deception),
          outcome <- ~w(success partial_success failure) do
        {_, strategy} =
          Mind.step(state(aldo, trust: 0.9), Map.put(move, :roll, roll(skill, outcome)))

        assert strategy == "confess"
      end
    end
  end

  describe "tail" do
    test "the tail has one roll line for a social roll and none without", %{aldo: aldo} do
      {plain, _} = Mind.step(state(aldo, []), deny_move(%{}))
      {d, _} = Mind.step(state(aldo, []), deny_move(%{roll: roll("intimidation", "success")}))

      refute Mind.tail(plain) =~ "The speaker's"

      assert Mind.tail(d) =~
               "The speaker's intimidation worked: you flinch, but you do not give anything away."

      [line] =
        Enum.filter(
          String.split(Mind.tail(d), "
"),
          &(&1 =~ "The speaker's")
        )

      refute line =~ ~r/\d/
    end
  end
end
