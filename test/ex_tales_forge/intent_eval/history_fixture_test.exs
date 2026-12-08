defmodule TalesForge.IntentEval.HistoryFixtureTest do
  use ExUnit.Case, async: true

  alias TalesForge.IntentEval

  @path "test/fixtures/intent_eval/history/items.jsonl"
  defp items, do: IntentEval.load_items(@path)

  test "the history set is its own split, with ids unique and gold labels filled by Case" do
    assert length(items()) == 48
    assert Enum.all?(items(), &(&1["split"] == "history"))
    assert items() |> Enum.map(& &1["id"]) |> Enum.uniq() |> length() == length(items())
    assert Enum.all?(items(), &is_binary(&1["gold"]["action"]))
    refute Enum.any?(items(), &(&1["id"] in ~w(hist-179f1a64-t12 hist-7aa51c61-t6)))
  end

  test "an item holds at most 10 prior exchanges and keeps no email or link" do
    for item <- items() do
      assert length(item["context"]["exchanges"]) <= 10
      refute Jason.encode!(item) =~ ~r/@\w|https?:\/\//
    end
  end

  test "the Gorim turns of c716026a are in it" do
    ids = Enum.map(items(), & &1["id"])
    assert Enum.all?(~w(t1 t2 t3 t4), &("hist-c716026a-#{&1}" in ids))
  end
end
