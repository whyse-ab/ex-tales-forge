defmodule TalesForge.IntentEval.HistoryFixtureTest do
  use ExUnit.Case, async: true

  alias TalesForge.IntentEval

  @path "test/fixtures/intent_eval/history/items.jsonl"
  defp items, do: IntentEval.load_items(@path)

  test "the history set is its own split, with ids unique and gold labels empty" do
    assert length(items()) >= 15
    assert Enum.all?(items(), &(&1["split"] == "history"))
    assert items() |> Enum.map(& &1["id"]) |> Enum.uniq() |> length() == length(items())
    assert Enum.all?(items(), &(&1["gold"]["action"] == nil and &1["reviewed"] == false))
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
