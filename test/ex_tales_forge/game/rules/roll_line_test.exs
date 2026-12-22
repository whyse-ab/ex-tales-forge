defmodule TalesForge.Game.Rules.RollLineTest do
  @moduledoc "The roll line under the GM text (QA 2026-10-14 21:15)."
  use ExUnit.Case, async: true

  alias TalesForge.Game.Rules.RollLine

  doctest RollLine
  doctest TalesForge.World.Coins
  doctest TalesForge.AI.Jev.Intent.Read, only: [text_skill: 2]

  test "a combat turn shows the exchange and the improvement" do
    mechanical = %{
      "skill" => "melee_combat",
      "roll" => 14,
      "outcome" => "partial_success",
      "combat" => %{
        "attacker" => "Elara Voss",
        "defender" => "Marta Kellen",
        "attack" => %{
          "skill" => "melee_combat",
          "level" => 2,
          "parry" => 10,
          "target" => 8,
          "roll" => 14,
          "hit" => false,
          "result" => "failure"
        },
        "defender_wounds" => 0,
        "defender_wound_max" => 3,
        "defender_vitality" => "ok",
        "counter" => nil
      },
      "improvements" => [
        %{
          "skill" => "melee_combat",
          "roll" => 15,
          "raw_skill" => 1,
          "improved" => true,
          "gain" => 1
        }
      ]
    }

    assert RollLine.text(mechanical) ==
             "Attack: d20 14 vs 8 (melee_combat 2, Marta Kellen's Parry 10): miss. " <>
               "Marta Kellen: 0/3 wounds. No counterattack. Skill improved: melee combat +1 (1 to 2)."
  end

  test "a failed improvement roll adds no marker" do
    mechanical = %{
      "skill" => "climbing",
      "roll" => 17,
      "effective_skill" => 4,
      "outcome" => "failure",
      "improvements" => [
        %{"skill" => "climbing", "roll" => 9, "raw_skill" => 0, "improved" => false}
      ]
    }

    assert RollLine.text(mechanical) == "Climbing: rolled 17, needed 4 or under — failure."
  end

  test "a roll-under failure line explains the target clearly (#1171)" do
    mechanical = %{
      "skill" => "persuasion",
      "roll" => 19,
      "effective_skill" => 3,
      "outcome" => "failure"
    }

    assert RollLine.text(mechanical) == "Persuasion: rolled 19, needed 3 or under — failure."
  end
end
