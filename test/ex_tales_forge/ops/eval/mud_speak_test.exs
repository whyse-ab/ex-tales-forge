defmodule TalesForge.Ops.Eval.MudSpeakTest do
  # The MUD-speak set of the chronicle reader (#974). Req.Test stubs the Jev
  # pick, so no test makes a Jev call.
  use ExUnit.Case, async: true

  alias TalesForge.Ops.Eval
  alias TalesForge.Ops.Eval.Readers
  alias TalesForge.Ops.Eval.Scene

  @path "test/fixtures/intent_eval/mud_speak/items.jsonl"
  @shapes ~w(plain_speech quote_speech directed_speech emote bare_reaction greeting goodbye
             third_person_action bare_command typo)

  defp items, do: Eval.load_items(@path)

  defp run(opts),
    do:
      Eval.run(
        [fixture: @path, split: "mud_speak", readers: [:chronicle], jev: [api_key: "test-key"]] ++
          opts
      )

  test "the set loads, with unique ids, its own split and a known shape for each row" do
    items = items()

    assert length(items) in 60..100
    assert items |> Enum.map(& &1["id"]) |> Enum.uniq() |> length() == length(items)
    assert Enum.all?(items, &(&1["split"] == "mud_speak"))
    assert Enum.all?(items, &(&1["category"] in @shapes))
    assert items |> Enum.map(& &1["category"]) |> Enum.uniq() |> Enum.sort() == Enum.sort(@shapes)
  end

  test "each gold command is none or a line that the menu of its scene builds" do
    for item <- items() do
      gold = item["gold"]["command"]
      rows = Scene.rows(item["context"])

      assert gold == "none" or
               TalesForge.ChronicleMenu.line?(
                 rows,
                 Scene.actor(),
                 Scene.commands(item["context"]),
                 gold
               ),
             "#{item["id"]}: #{gold}"
    end
  end

  test "a line with a character who is not in the scene is not on the menu" do
    [item | _] = items()

    refute TalesForge.ChronicleMenu.line?(
             Scene.rows(item["context"]),
             Scene.actor(),
             Scene.commands(item["context"]),
             "/say to nobody here"
           )
  end

  test "an open offer puts /accept and /decline in the menu" do
    [offered | _] = Enum.filter(items(), & &1["context"]["open_offer"])

    assert TalesForge.ChronicleMenu.line?(
             Scene.rows(offered["context"]),
             Scene.actor(),
             Scene.commands(offered["context"]),
             "/accept"
           )

    refute TalesForge.ChronicleMenu.line?(
             Scene.rows(offered["context"]),
             Scene.actor(),
             Scene.commands(Map.delete(offered["context"], "open_offer")),
             "/accept"
           )
  end

  test "the row lists all the people at its place: an NPC who starts there and is not listed is nowhere" do
    place = &TalesForge.Game.Chronicle.Facts.place(Scene.rows(&1), &2)
    alone = %{"location_id" => "valley_inn", "present_npcs" => []}
    listed = %{alone | "present_npcs" => [%{"id" => "innkeep"}]}

    assert place.(alone, "innkeep") == nil
    assert place.(listed, "innkeep") == "valley_inn"
    # An NPC who starts at another place stays at its start place.
    assert place.(alone, "guild_steward") == "market_square"
  end

  test "a leading ' goes to the parser and makes no Jev call" do
    test = self()

    Req.Test.stub(Jev.HTTP, fn conn ->
      send(test, :jev_called)
      Jev.Test.respond(conn, verb: :none)
    end)

    quoted = Enum.filter(items(), &String.starts_with?(&1["text"], "'"))
    assert quoted != []

    for item <- quoted do
      reading = Readers.read(:chronicle, %Readers.Input{item: item}, jev: [api_key: "test-key"])
      assert %{path: :parser, called: false} = reading
      assert reading.command == item["gold"]["command"], item["id"]
    end

    refute_received :jev_called
  end

  test "the report shows accuracy overall and per shape, and the misses" do
    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, verb: :none))

    {report, %{metrics: %{chronicle: m}}} = run([])

    assert report =~ "## chronicle"
    assert report =~ "| Shape | Right | Accuracy |"
    assert report =~ "| emote | 7/7 (100.0%) | 100.0% |"

    assert report =~
             "| ms-ps01 | plain_speech | Good evening, mam | `/say to brenna holt` | `none` |"

    assert Enum.map(m.shapes, &elem(&1, 0)) == Enum.sort(@shapes)
    # A short yes or no to an open offer is read in Elixir, with no Jev call (#977).
    assert m.jev_calls ==
             Enum.count(
               items(),
               &(not String.starts_with?(&1["text"], "'") and
                   &1["id"] not in ~w(ms-br05 ms-br06 ms-br07 ms-br10))
             )
  end
end
