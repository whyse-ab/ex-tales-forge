defmodule TalesForge.IntentEval.ReadersRequestTest do
  use ExUnit.Case, async: true

  alias TalesForge.AI.Jev.Reading
  alias TalesForge.AI.Jev.SelfCheck
  alias TalesForge.IntentEval
  alias TalesForge.IntentEval.{JevOpts, Readers}

  @worlds "test/fixtures/intent_eval/worlds.json"
  @fixture "test/fixtures/intent_eval/items.jsonl"

  defp today(context, text) do
    candidates = Reading.candidates(context)
    questions = SelfCheck.ask(Reading.questions(candidates))
    state = Reading.state(context, text)
    %{candidates: candidates, state: state, questions: questions}
  end

  defp fixture_cases do
    worlds = IntentEval.load_worlds(@worlds)

    @fixture
    |> IntentEval.load_items()
    |> Enum.filter(&(&1["split"] == "tune"))
    |> Enum.map(fn item ->
      {item["id"], IntentEval.build_context(item, worlds), item["text"]}
    end)
  end

  test "default switches reproduce today's request byte for byte" do
    for {id, context, text} <- fixture_cases() do
      expected = today(context, text)
      actual = Readers.request(context, text, %JevOpts{})

      assert actual == expected, "#{id}: request maps differ under default switches"

      assert Jason.encode!(actual.state) == Jason.encode!(expected.state),
             "#{id}: state JSON differs under default switches"

      assert Readers.request_key(actual.state, actual.questions, "jev-1.13.0") ==
               Readers.request_key(expected.state, expected.questions, "jev-1.13.0"),
             "#{id}: cache key differs under default switches"
    end
  end

  test "an empty switches keyword is the same as today's request" do
    [{_id, context, text} | _] = fixture_cases()
    assert Readers.request(context, text) == today(context, text)
  end

  test "skill_split adds the split question only when on" do
    [{_id, context, text} | _] = fixture_cases()
    refute Keyword.has_key?(Readers.request(context, text).questions, :split)

    on = Readers.request(context, text, %JevOpts{skill_split: true})
    assert Keyword.has_key?(on.questions, :split)
    refute Keyword.has_key?(today(context, text).questions, :split)
  end

  test "the player's line keeps 600 characters and a wider limit keeps more" do
    [{_id, context, _text} | _] = fixture_cases()
    text = String.duplicate("P", 1500)

    assert Readers.request(context, text).state["player_text"] == String.slice(text, 0, 600)
    assert Readers.request(context, text).state == today(context, text).state

    wide = Readers.request(context, text, %JevOpts{player_chars: 1200})
    assert String.length(wide.state["player_text"]) == 1200
  end

  test "the window sends the last exchanges, as many as the switches allow" do
    [{_id, context, text} | _] = fixture_cases()

    exchanges = for i <- 1..4, do: %{"player" => "line #{i}", "reply" => "reply #{i}"}
    context = Map.put(context, "exchanges", exchanges)

    players = fn switches ->
      context
      |> Readers.request(text, switches)
      |> get_in([:state, "recent_exchanges"])
      |> List.wrap()
      |> Enum.map(& &1["player"])
    end

    assert players.(%JevOpts{window: 0}) == []
    assert players.(%JevOpts{window: 1}) == ["line 4"]
    assert players.(%JevOpts{window: 3}) == ["line 2", "line 3", "line 4"]
    assert players.(%JevOpts{window: 3, window_tokens: 5}) == ["line 4"]

    refute Map.has_key?(
             Readers.request(context, text, %JevOpts{window: 0}).state,
             "last_narration"
           )
  end

  test "a pad fills a short window, oldest first, and leaves a full one alone" do
    [{_id, context, text} | _] = fixture_cases()
    pad = for i <- 1..5, do: %{"player" => "pad #{i}", "reply" => "r"}
    context = Map.put(context, "exchanges", [%{"player" => "real", "reply" => "r"}])

    players = fn n ->
      context
      |> Readers.request(text, %JevOpts{window: n, window_pad: pad})
      |> get_in([:state, "recent_exchanges"])
      |> Enum.map(& &1["player"])
    end

    assert players.(1) == ["real"]
    assert players.(3) == ["pad 1", "pad 2", "real"]
  end
end
