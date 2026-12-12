defmodule TalesForge.Ops.Admin.TurnDiffTest do
  use ExUnit.Case, async: true

  alias TalesForge.Ops.Admin.TurnDiff

  test "a changed line is marked removed and added" do
    assert TurnDiff.compare("a\nb\nc", "a\nB\nc") ==
             {:diff, [eq: "a", del: "b", ins: "B", eq: "c"]}
  end

  test "equal text gives no marks" do
    assert TurnDiff.compare("a\nb", "a\nb") == {:diff, [eq: "a", eq: "b"]}
  end

  test "a missing previous section gives plain content" do
    assert TurnDiff.compare(nil, "a") == {:plain, :no_previous_data}
    assert TurnDiff.compare(:no_turn, "a") == {:plain, :no_previous_turn}
    assert TurnDiff.compare("a", nil) == {:plain, nil}
  end
end
