defmodule TalesForge.IntentEvalTest do
  use ExUnit.Case, async: true

  alias TalesForge.IntentEval

  setup do
    # Every Jev call in this process gets the same benign "speak" answer.
    Req.Test.stub(Jev.HTTP, fn conn ->
      Jev.Test.respond(conn,
        action: :speak,
        skill: :none,
        later: :none,
        safety: :benign,
        confidence: %{action: 0.9}
      )
    end)

    :ok
  end

  test "run scores the jev and heuristic readers and renders a report" do
    {report, results} =
      IntentEval.run(
        split: "tune",
        readers: [:jev, :heuristic],
        limit: 20,
        jev: [api_key: "test-key"]
      )

    assert is_binary(report)
    assert report =~ "# Intent evaluation"
    assert report =~ "## jev"
    assert report =~ "## heuristic"

    jev = results.metrics[:jev]
    assert jev.usable == 20
    assert jev.status_counts[:ok] == 20
    # Every stubbed answer is "speak", so action accuracy is a real number.
    assert is_number(jev.fields.action.rate)
  end

  test "the heuristic reads self-checks on the tune split and the report shows them; jev only with JEV_SELF_CHECK=on" do
    {report, results} =
      IntentEval.run(split: "tune", readers: [:jev, :heuristic], jev: [api_key: "test-key"])

    heuristic = results.metrics[:heuristic].self_check
    assert heuristic.accuracy.n >= 8
    assert heuristic.read == length(results.items)
    assert results.metrics[:jev].self_check.read == 0
    assert report =~ "### Self-check (coins / pack)"
  end

  test "the holdout split carries items and stays separate from tune" do
    tune =
      IntentEval.load_items("test/fixtures/intent_eval/items.jsonl")
      |> Enum.filter(&(&1["split"] == "tune"))

    hold =
      IntentEval.load_items("test/fixtures/intent_eval/items.jsonl")
      |> Enum.filter(&(&1["split"] == "holdout"))

    assert length(hold) > 0
    assert length(tune) > length(hold)

    assert MapSet.disjoint?(
             MapSet.new(Enum.map(tune, & &1["id"])),
             MapSet.new(Enum.map(hold, & &1["id"]))
           )
  end

  test "build_context turns a fixture item into a live intent context" do
    worlds = IntentEval.load_worlds("test/fixtures/intent_eval/worlds.json")

    item =
      IntentEval.load_items("test/fixtures/intent_eval/items.jsonl")
      |> Enum.find(&(&1["id"] == "h-q01"))

    context = IntentEval.build_context(item, worlds)

    assert context["variant"] == "default"
    assert is_list(context["present_npcs"])
    assert is_map(context["places"])
    assert context["location_id"] == item["context"]["location_id"]
  end

  describe "build_context exchanges" do
    defp context_of(ctx) do
      worlds = IntentEval.load_worlds("test/fixtures/intent_eval/worlds.json")

      item = %{
        "context" => Map.merge(%{"world" => "1e9114ed", "location_id" => "valley_inn"}, ctx)
      }

      IntentEval.build_context(item, worlds)["exchanges"]
    end

    test "the last player line has last_narration as its reply, earlier lines have none" do
      lines = [
        %{"action" => "one", "outcome" => "none"},
        %{"action" => "two", "outcome" => "none"}
      ]

      assert context_of(%{"recent_turns" => lines, "last_narration" => "Brenna nods."}) ==
               [%{"player" => "one"}, %{"player" => "two", "reply" => "Brenna nods."}]
    end

    test "with no player line last_narration is the opening scene; with nothing there is none" do
      assert context_of(%{"recent_turns" => [], "last_narration" => "Rain."}) ==
               [%{"player" => nil, "reply" => "Rain."}]

      assert context_of(%{}) == []
    end

    test "an item's own exchanges win" do
      own = [%{"player" => "x", "reply" => "y"}]
      assert context_of(%{"exchanges" => own, "last_narration" => "Rain."}) == own
    end
  end
end
