defmodule TalesForge.Scenario.ClarifyTest do
  @moduledoc "A missing argument asks back and books nothing (#946, decision 0035)."
  use TalesForge.DataCase, async: false

  import TalesForge.Scenario

  test "/sell and /sell axe ask for the missing words; /dance is an unknown command" do
    s = new(:tin_valley)

    s = play(s, ["/sell"])
    assert_clarify(s, %{verb: "sell", argument: :item, problem: :missing})
    assert_tick(s, 0)

    s = play(s, ["/sell axe"])
    assert_clarify(s, %{verb: "sell", argument: :person, problem: :missing})
    assert_tick(s, 0)

    s = play(s, ["/dance"])
    assert_refused(s, "unknown command")
  end
end
