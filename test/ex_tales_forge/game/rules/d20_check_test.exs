defmodule TalesForge.Game.Rules.D20CheckTest do
  @moduledoc """
  Acceptance tests for the return to d20 (issue #991): the roll-under outcome
  rules of `Mechanics.resolve_check/3`, with injected rolls.

  A roll at or under the effective skill is a success. A roll up to skill + 3
  is a partial success. A natural 1 always succeeds. A natural 20 fails, but
  it is a partial success when the raw skill is 15 or more.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Game.Rules.Mechanics

  defp outcome(roll, skill), do: Mechanics.resolve_check(roll, skill, skill)
  defp outcome(roll, skill, raw), do: Mechanics.resolve_check(roll, skill, raw)

  for skill <- [0, 1, 3, 5, 8, 12, 16] do
    test "skill #{skill}: every roll 1..20 lands in the right band" do
      skill = unquote(skill)

      for roll <- 1..20 do
        expected =
          cond do
            roll == 1 -> "success"
            roll == 20 and skill >= 15 -> "partial_success"
            roll == 20 -> "failure"
            roll <= skill -> "success"
            roll <= skill + 3 -> "partial_success"
            true -> "failure"
          end

        assert outcome(roll, skill) == expected, "skill #{skill}, roll #{roll}"
      end
    end
  end

  test "natural 1 always succeeds, even above skill + 3" do
    for skill <- [0, 1, 5], do: assert(outcome(1, skill) == "success")
  end

  test "a roll equal to the skill succeeds, and skill + 1 does not" do
    for skill <- [2, 5, 9, 14] do
      assert outcome(skill, skill) == "success"
      assert outcome(skill + 1, skill) == "partial_success"
    end
  end

  test "skill + 1 to skill + 3 is a partial success, and skill + 4 is a failure" do
    for skill <- [2, 5, 9] do
      for roll <- (skill + 1)..(skill + 3), do: assert(outcome(roll, skill) == "partial_success")
      assert outcome(skill + 4, skill) == "failure"
    end
  end

  test "natural 20 fails below raw 15 and is a partial success at 15" do
    assert outcome(20, 14, 14) == "failure"
    assert outcome(20, 15, 15) == "partial_success"
    assert outcome(20, 19, 16) == "partial_success"
    # The raw level decides, not the effective level.
    assert outcome(20, 16, 14) == "failure"
  end

  describe "perform_and_apply with injected rolls" do
    defp char(level, dex \\ 10),
      do: %{"skills" => %{"stealth" => level}, "stats" => %{"DEX" => dex}}

    test "an untrained skill uses the untrained floor" do
      # stealth is DEX 10: untrained it is 10 div 3 = 3
      {_c, r} =
        Mechanics.perform_and_apply(%{"skills" => %{}, "stats" => %{"DEX" => 10}}, "stealth",
          roll: 3
        )

      assert {r.effective_skill, r.outcome} == {3, "success"}

      {_c, r} =
        Mechanics.perform_and_apply(%{"skills" => %{}, "stats" => %{"DEX" => 10}}, "stealth",
          roll: 7
        )

      assert r.outcome == "failure"
    end

    test "natural 20 at raw 15 is a partial success and banks one LP" do
      {c, r} = Mechanics.perform_and_apply(char(15), "stealth", roll: 20)
      assert r.outcome == "partial_success"
      assert c["learning_points"]["stealth"] == 1.0
    end

    test "natural 20 below raw 15 is a failure and banks one LP" do
      {c, r} = Mechanics.perform_and_apply(char(5), "stealth", roll: 20)
      assert r.outcome == "failure"
      assert c["learning_points"]["stealth"] == 1.0
    end

    test "outcomes are success, partial success or failure only" do
      outcomes =
        for level <- 0..20, roll <- 1..20 do
          {_c, r} = Mechanics.perform_and_apply(char(level), "stealth", roll: roll)
          r.outcome
        end

      assert Enum.uniq(outcomes) |> Enum.sort() == ["failure", "partial_success", "success"]
    end
  end
end
