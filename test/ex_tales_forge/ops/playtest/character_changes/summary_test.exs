defmodule TalesForge.Ops.Playtest.CharacterChanges.SummaryTest do
  use ExUnit.Case, async: true

  alias TalesForge.Ops.Playtest.CharacterChanges.{RunMetrics, Summary}

  doctest Summary

  describe "summarize/1" do
    test "batch summary: share, median and mean" do
      runs = [
        %RunMetrics{
          memories_added: 1,
          npcs_changed: 1,
          relationship_changed?: true,
          attitude_changed?: true
        },
        %RunMetrics{memories_added: 3, npcs_changed: 2, reactions_tracked?: true},
        %RunMetrics{memories_added: 8, npcs_changed: 0}
      ]

      assert %Summary{
               runs: 3,
               attitude_changed: 1,
               relationship_changed: 1,
               stance_changed: 0,
               reaction_runs: 1,
               memories_median: 3.0,
               memories_mean: 4.0,
               npcs_changed_median: 1.0,
               npcs_changed_mean: 1.0,
               attitude_npcs_median: +0.0
             } = summary = Summary.summarize(runs)

      assert_in_delta summary.attitude_changed_share, 1 / 3, 1.0e-9

      assert %Summary{runs: 0, attitude_changed_share: nil, memories_median: nil} =
               Summary.summarize([])
    end
  end
end
