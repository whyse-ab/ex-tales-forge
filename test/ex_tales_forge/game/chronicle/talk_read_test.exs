defmodule TalesForge.Game.Chronicle.TalkReadTest do
  # Issue #977: the Elixir part of the free-text read. No test makes a Jev call.
  use ExUnit.Case, async: true

  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Talk.Read
  alias TalesForge.Ops.Eval
  alias TalesForge.Ops.Eval.Scene

  @path "test/fixtures/intent_eval/mud_speak/items.jsonl"

  defp context(id) do
    @path |> Eval.load_items() |> Enum.find(&(&1["id"] == id)) |> Map.fetch!("context")
  end

  # The Valley Inn scene of `id` with `extra` more NPCs of the pack here.
  defp busy(id, extra) do
    context = context(id)
    present = Enum.map(context["present_npcs"], & &1["id"])
    more = ~w(prospector drover herb_wife) |> Enum.reject(&(&1 in present)) |> Enum.take(extra)
    npcs = context["present_npcs"] ++ Enum.map(more, &%{"id" => &1, "name" => &1})
    Scene.rows(Map.put(context, "present_npcs", npcs))
  end

  describe "the yes/no rule" do
    test "while an offer is open, a short yes is /accept and a short no is /decline" do
      rows = Scene.rows(context("ms-br05"))

      for text <- ["ok", "yes", "Yes.", "yeah", "yep", "aye", "sure"] do
        assert Read.answer(rows, "player", text) == "/accept", text
      end

      for text <- ["no", "nah", "nope", "no thanks", "No, thanks!"] do
        assert Read.answer(rows, "player", text) == "/decline", text
      end

      assert Read.answer(rows, "player", "hmm") == nil
      assert Read.answer(rows, "player", "yes, but how much?") == nil
    end

    test "with no open offer, a short yes or no goes to Jev as speech" do
      rows = Scene.rows(context("ms-br03"))

      for text <- ["ok", "yes", "sure", "no", "nah", "no thanks"] do
        assert Read.answer(rows, "player", text) == nil, text
      end
    end
  end

  test "a busy scene with 6 people has at most 254 catalogue lines" do
    rows = busy("ms-ds04", 3)
    assert length(TalesForge.Game.Chronicle.Facts.perceived(rows, "player").people) == 6
    assert length(Allowed.commands(rows, "player")) <= 254
  end

  describe "the listener" do
    test "is the person the line names" do
      rows = Scene.rows(context("ms-ds04"))

      for {text, person} <- [
            {"Rusk: what do you want?", "rusk"},
            {"Cobb, put the club down.", "cobb"},
            {"`Rusk leave her alone", "rusk"},
            {"hello Rusk", "rusk"},
            {"bye Cobb", "cobb"},
            {~s("Evening, Brenna"), "innkeep"},
            {"Brenna, is Rusk a regular here?", "innkeep"}
          ] do
        assert Read.listener(rows, "player", text) == person, text

        assert String.ends_with?(
                 Read.command({rows, "player"}, "/say", text),
                 " to " <> TalesForge.Game.Chronicle.Facts.word(rows, person)
               ),
               text
      end
    end

    test "is the one other person here when the line names nobody" do
      rows = Scene.rows(context("ms-ps01"))
      assert Read.listener(rows, "player", "Good evening, mam") == "innkeep"

      assert Read.command({rows, "player"}, "/say", ~s("Hello there")) ==
               "/say Hello there to brenna holt"
    end
  end

  test "the code fills the person of a trade or ask line" do
    rows = Scene.rows(context("ms-ds04"))

    assert Read.command({rows, "player"}, "/give rations", "give 2 rations to brenna") ==
             "/give rations to brenna holt"

    assert Read.command(
             {rows, "player"},
             "/ask about busy_nights",
             "ask brenna about busy nights"
           ) ==
             "/ask brenna holt about busy_nights"

    assert Read.command({rows, "player"}, "/buy Bowl of Stew", "buy stew from brenna") ==
             "/buy Bowl of Stew from brenna holt"

    alone = Scene.rows(context("ms-bc02"))
    assert Read.command({alone, "player"}, "/buy Ale", "buy ale") == "/buy Ale from brenna holt"
    assert Read.command({alone, "player"}, "/look", "look") == "/look"
  end
end
