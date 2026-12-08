defmodule TalesForge.IntentEval.SaydoTest do
  use ExUnit.Case, async: true

  alias TalesForge.Game.JevIntent
  alias TalesForge.IntentEval.{JevOpts, Saydo}

  doctest Saydo

  test "--saydo reads none, correct and wrong, and rejects anything else" do
    assert JevOpts.from_flags([], fn _ -> nil end).saydo == nil
    assert JevOpts.from_flags([saydo: "none"], fn _ -> nil end).saydo == nil
    assert JevOpts.from_flags([saydo: "correct"], fn _ -> nil end).saydo == :correct
    assert JevOpts.from_flags([saydo: "wrong"], fn _ -> nil end).saydo == :wrong
    assert_raise ArgumentError, fn -> JevOpts.from_flags([saydo: "maybe"], fn _ -> nil end) end
  end

  test "the state has a saydo key only when the context sets it; the line stays whole" do
    line = ~s(I walk north and say "hello" to the guard)
    refute Map.has_key?(JevIntent.state(%{}, line), "saydo")
    refute Map.has_key?(JevIntent.state(%{"saydo" => "maybe"}, line), "saydo")

    for mode <- ~w(say do) do
      state = JevIntent.state(%{"saydo" => mode}, line)
      assert state["saydo"] == mode
      assert state["player_text"] == line
    end
  end
end
