defmodule TalesForge.Game.Rules.ProgressionCharacterizationTest do
  @moduledoc """
  Characterization of `Progression.resolve_rest/3` before round 2 PR 7: exact
  outputs from main, with every roll injected. Pure, no LLM calls.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Game.Rules.Progression

  # Skills below and at or above the reflection level (10), banked LP as a
  # float, an integer, a string and zero, and a skill with LP but no level.
  @character %{
    "skills" => %{"climbing" => 5, "stealth" => 12, "lore" => 11, "dodge" => 2, "zeal" => 14},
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
    "climbing" => [3, 11],
    "stealth" => [18, 19],
    "swim" => [19],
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
                    "climbing" => 6,
                    "dodge" => 2,
                    "lore" => 11,
                    "stealth" => 12,
                    "swim" => 1,
                    "zeal" => 14
                  }
                },
                [
                  %{
                    "improved" => false,
                    "lp_spent" => 2,
                    "raw_skill" => 5,
                    "roll" => 3,
                    "skill" => "climbing"
                  },
                  %{
                    "effective_after" => 6,
                    "effective_before" => 5,
                    "gain" => 1,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 2,
                    "raw_skill" => 5,
                    "roll" => 11,
                    "skill" => "climbing"
                  },
                  %{
                    "effective_after" => 1,
                    "effective_before" => 3,
                    "gain" => 1,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 1,
                    "raw_skill" => 0,
                    "roll" => 19,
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
                    "climbing" => 6,
                    "dodge" => 2,
                    "lore" => 11,
                    "stealth" => 12,
                    "swim" => 1,
                    "zeal" => 14
                  }
                },
                [
                  %{
                    "improved" => false,
                    "lp_spent" => 2,
                    "raw_skill" => 5,
                    "roll" => 3,
                    "skill" => "climbing"
                  },
                  %{
                    "effective_after" => 6,
                    "effective_before" => 5,
                    "gain" => 1,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 2,
                    "raw_skill" => 5,
                    "roll" => 11,
                    "skill" => "climbing"
                  },
                  %{
                    "improved" => false,
                    "lp_cleared" => 0,
                    "lp_spent" => 4,
                    "raw_skill" => 11,
                    "roll" => 10,
                    "skill" => "lore"
                  },
                  %{
                    "effective_after" => 1,
                    "effective_before" => 3,
                    "gain" => 1,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 1,
                    "raw_skill" => 0,
                    "roll" => 19,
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
                    "climbing" => 6,
                    "dodge" => 2,
                    "lore" => 11,
                    "stealth" => 12,
                    "zeal" => 14
                  }
                },
                [
                  %{
                    "improved" => false,
                    "lp_spent" => 2,
                    "raw_skill" => 5,
                    "roll" => 3,
                    "skill" => "climbing"
                  },
                  %{
                    "effective_after" => 6,
                    "effective_before" => 5,
                    "gain" => 1,
                    "improved" => true,
                    "lp_cleared" => 1,
                    "lp_spent" => 2,
                    "raw_skill" => 5,
                    "roll" => 11,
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
                    "climbing" => 5,
                    "dodge" => 2,
                    "lore" => 11,
                    "stealth" => 12,
                    "zeal" => 14
                  }
                }, [], []}
    end

    test "no learning points" do
      assert Progression.resolve_rest(%{}) == {%{}, [], []}
    end
  end
end
