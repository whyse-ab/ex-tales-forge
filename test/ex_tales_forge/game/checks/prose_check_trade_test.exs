defmodule TalesForge.Game.Checks.ProseCheckTradeTest do
  @moduledoc """
  Issue #847: the `:item` kind of `TalesForge.Game.Checks.ProseCheck` on the
  prose of session c1b90ed0. Goods that the prose hands over on a turn
  with no trade and no gift are a mismatch. A booked trade or a booked
  gift (a trade at 0c) is not. Pure.
  """
  use ExUnit.Case, async: true

  alias TalesForge.Game.Checks.ProseCheck

  @stew %{"id" => "stew_bowl", "name" => "Bowl of Stew", "quantity" => 1}
  @mug %{"id" => "ale_mug", "name" => "Ale", "quantity" => 1}

  defp record(delta, gained),
    do: %{
      "coins" => %{"delta_copper" => delta},
      "items" => %{"gained" => gained, "lost" => []},
      "location" => %{"from" => "valley_inn", "to" => "valley_inn"},
      "clock" => %{"tick_before" => 72, "tick_after" => 73}
    }

  defp items(prose, record),
    do: prose |> ProseCheck.check(record) |> Enum.filter(&(&1.kind == :item))

  test "turn 1: a free mug slid over with no gift is a mismatch" do
    prose =
      ~s("First one on the house for a civil tongue on a night like this." ) <>
        "Brenna slides a mug of ale over to you."

    assert [%{kind: :item, detail: "mug of ale"}] = items(prose, record(0, []))
  end

  test "stew ladled into a bowl in front of you with no trade is a mismatch" do
    prose = "Brenna ladles thick stew into a bowl in front of you."
    assert [%{kind: :item, detail: "thick stew"}] = items(prose, record(0, []))
  end

  test "a mug slid across the bar to you with no trade is a mismatch" do
    prose = "Brenna slides a mug across the bar to you."
    assert [%{kind: :item, detail: "mug"}] = items(prose, record(0, []))
  end

  test "turn 4: the stew served after a booked 5c trade is not a mismatch" do
    prose =
      "Brenna takes the five coppers, ladles stew into a bowl in front of you " <>
        "and slides the bowl of stew across to you."

    assert items(prose, record(-5, [])) == []
  end

  test "a booked gift (a trade at 0c) is not a mismatch" do
    prose = "Brenna slides a mug of ale over to you."
    assert items(prose, record(0, [@mug])) == []
    assert items("Brenna hands you a bowl of stew.", record(0, [@stew])) == []
  end

  test "turn 3: a price quoted with no coins handed over is not a coin mismatch" do
    quote_text = ~s("Five copper for the stew, love, and it's hot from the pot.")

    assert ProseCheck.check(quote_text, record(0, [])) == []
    assert ProseCheck.check("The stew costs five copper.", record(0, [])) == []
    assert [%{kind: :coins}] = ProseCheck.check("You slide five copper across.", record(0, []))
  end
end
