defmodule TalesForge.Ops.Admin.TurnDiff.HunksTest do
  @moduledoc "Hunks of a turn diff, like git diff (#837)."
  use ExUnit.Case, async: true

  alias TalesForge.Ops.Admin.TurnDiff
  alias TalesForge.Ops.Admin.TurnDiff.Hunks

  describe "build/2" do
    test "one change in the middle of 200 lines gives one hunk of 7 lines and two hidden rows" do
      lines = for i <- 1..200, do: if(i == 100, do: {:ins, "new"}, else: {:eq, "line #{i}"})

      assert [hidden: first, hunk: hunk, hidden: last] = Hunks.build(lines)
      assert length(hunk) == 7
      assert Enum.at(hunk, 3) == {:ins, "new"}
      assert length(first) == 96
      assert length(last) == 97
    end

    test "two changes closer than 6 lines share one hunk" do
      lines =
        for i <- 1..40, do: if(i in [10, 16], do: {:del, "old #{i}"}, else: {:eq, "line #{i}"})

      assert [hidden: _before, hunk: hunk, hidden: _after] = Hunks.build(lines)
      assert length(hunk) == 13
    end

    test "two changes further apart give two hunks" do
      lines =
        for i <- 1..40, do: if(i in [10, 18], do: {:del, "old #{i}"}, else: {:eq, "line #{i}"})

      assert [hidden: _, hunk: _, hidden: [eq: "line 14"], hunk: _, hidden: _] =
               Hunks.build(lines)
    end

    test "no change gives unchanged" do
      assert {:diff, lines} = TurnDiff.compare("a\nb\nc", "a\nb\nc")
      assert Hunks.build(lines) == :unchanged
    end

    test "a change near the start shows all lines before it" do
      assert Hunks.build(eq: "a", ins: "b", eq: "c") == [hunk: [eq: "a", ins: "b", eq: "c"]]
    end
  end
end
