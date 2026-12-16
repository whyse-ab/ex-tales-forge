defmodule TalesForge.Game.Rules.ProgressionCharacterizationTest do
  @moduledoc """
  Characterization of `Progression.resolve_rest/3` before round 2 PR 7: exact
  outputs from main, with every roll injected. Pure, no LLM calls.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Game.Rules.Progression

  # Skills below and at or above the reflection level (50), banked LP as a
  # float, an integer, a string and zero, and a skill with LP but no level.
  @character %{
    "skills" => %{"climbing" => 25, "stealth" => 60, "lore" => 55, "dodge" => 10, "zeal" => 70},
    "learning_points" => %{
      "climbing" => 5.0,
      "stealth" => 3,
      "lore" => "4.5",
      "dodge" => 0.0,
      "zeal" => 2.0,
      "swim" => 2.0
    }
  }

  @rolls %{
    "climbing" => [3, {55, 5}],
    "stealth" => [90, 91],
    "swim" => [{99, 4}],
    "lore" => [10]
  }

  describe "resolve_rest/3" do
    test "alphabetical; skills that need reflection are pending, in order" do
      assert Progression.resolve_rest(@character, @rolls) ==
               {%{
                  "learning_points" => %{
                    "climbing" => 0.0,
                    "dodge" => 0.0,
                    "lore" => "4.5",
                    "stealth" => 3,
                    "swim" => 0.0,
                    "zeal" => 2.0
                  },
                  "skills" => %{
                    "climbing" => 30,
                    "dodge" => 10,
                    "lore" => 55,
                    "stealth" => 60,
                    "swim" => 4,
                    "zeal" => 70
                  }
                },
                [
                  %{
                    "improved" => false,
                    "lp_spent" => 2,
                    "raw_skill" => 25,
                    "roll" => 3,
                    "skill" => "climbing"
                  },
                  %{
                    "effective_after" => 30,
                    "effective_before" => 25,
                    "gain" => 5,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 2,
                    "raw_skill" => 25,
                    "roll" => 55,
                    "skill" => "climbing"
                  },
                  %{
                    "effective_after" => 4,
                    "effective_before" => 15,
                    "gain" => 4,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 1,
                    "raw_skill" => 0,
                    "roll" => 99,
                    "skill" => "swim"
                  }
                ], ["lore", "stealth", "zeal"]}
    end

    test "a reflected skill rolls; the rest stay pending" do
      assert Progression.resolve_rest(@character, @rolls, reflected: ["lore"]) ==
               {%{
                  "learning_points" => %{
                    "climbing" => 0.0,
                    "dodge" => 0.0,
                    "lore" => 0.0,
                    "stealth" => 3,
                    "swim" => 0.0,
                    "zeal" => 2.0
                  },
                  "skills" => %{
                    "climbing" => 30,
                    "dodge" => 10,
                    "lore" => 55,
                    "stealth" => 60,
                    "swim" => 4,
                    "zeal" => 70
                  }
                },
                [
                  %{
                    "improved" => false,
                    "lp_spent" => 2,
                    "raw_skill" => 25,
                    "roll" => 3,
                    "skill" => "climbing"
                  },
                  %{
                    "effective_after" => 30,
                    "effective_before" => 25,
                    "gain" => 5,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 2,
                    "raw_skill" => 25,
                    "roll" => 55,
                    "skill" => "climbing"
                  },
                  %{
                    "improved" => false,
                    "lp_cleared" => 0,
                    "lp_spent" => 4,
                    "raw_skill" => 55,
                    "roll" => 10,
                    "skill" => "lore"
                  },
                  %{
                    "effective_after" => 4,
                    "effective_before" => 15,
                    "gain" => 4,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 1,
                    "raw_skill" => 0,
                    "roll" => 99,
                    "skill" => "swim"
                  }
                ], ["stealth", "zeal"]}
    end

    test "only: the named skills" do
      assert Progression.resolve_rest(@character, @rolls, only: ["zeal", "climbing", "stealth"]) ==
               {%{
                  "learning_points" => %{
                    "climbing" => 0.0,
                    "dodge" => 0.0,
                    "lore" => "4.5",
                    "stealth" => 3,
                    "swim" => 2.0,
                    "zeal" => 2.0
                  },
                  "skills" => %{
                    "climbing" => 30,
                    "dodge" => 10,
                    "lore" => 55,
                    "stealth" => 60,
                    "zeal" => 70
                  }
                },
                [
                  %{
                    "improved" => false,
                    "lp_spent" => 2,
                    "raw_skill" => 25,
                    "roll" => 3,
                    "skill" => "climbing"
                  },
                  %{
                    "effective_after" => 30,
                    "effective_before" => 25,
                    "gain" => 5,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 2,
                    "raw_skill" => 25,
                    "roll" => 55,
                    "skill" => "climbing"
                  }
                ], ["stealth", "zeal"]}
    end

    test "only: [] rests nothing" do
      assert Progression.resolve_rest(@character, %{}, only: [], reflected: ["stealth"]) ==
               {%{
                  "learning_points" => %{
                    "climbing" => 5.0,
                    "dodge" => 0.0,
                    "lore" => "4.5",
                    "stealth" => 3,
                    "swim" => 2.0,
                    "zeal" => 2.0
                  },
                  "skills" => %{
                    "climbing" => 25,
                    "dodge" => 10,
                    "lore" => 55,
                    "stealth" => 60,
                    "zeal" => 70
                  }
                }, [], []}
    end

    test "no learning points" do
      assert Progression.resolve_rest(%{}) == {%{}, [], []}
    end
  end
end
