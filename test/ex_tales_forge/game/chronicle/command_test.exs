defmodule TalesForge.Game.Chronicle.CommandTest do
  # Issue #995: a command is one struct. No test makes a Jev call.
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Chronicle.Talk.Read
  alias TalesForge.Scenario

  defp slots(%Command{} = c),
    do: Map.take(c, [:verb, :actor, :who, :what, :where, :about, :words])

  defp from_slash(rows, actor, input) do
    {:ok, command} = Commands.parse({rows, actor}, input)
    command
  end

  defp from_jev(rows, actor, text, answers) do
    {:ok, command} = Read.command({rows, actor}, text, answers)
    command
  end

  defp refusals(rows), do: Enum.filter(rows, &(&1.kind == "chronicle.refusal"))

  describe "the same Command from a slash command and from Jev slot answers" do
    setup do
      s = Scenario.new(:tin_valley)
      %{s: s, rows: Scenario.rows(s), me: s.actor, brenna: Scenario.id(s, "innkeep")}
    end

    test "/give 2 rations to brenna holt", %{rows: rows, me: me, brenna: brenna} do
      slash = from_slash(rows, me, "/give 2 rations to brenna holt")

      jev =
        from_jev(rows, me, "give 2 rations to brenna", %{
          verb: "/give",
          item: "2 rations",
          person: "brenna holt"
        })

      assert slots(slash) == slots(jev)
      assert %Command{verb: :give, who: ^brenna, what: {2, "rations"}} = slash
    end

    test "/say with a person", %{rows: rows, me: me, brenna: brenna} do
      slash = from_slash(rows, me, "/say Good evening, mam to brenna")
      jev = from_jev(rows, me, "Good evening, mam", %{verb: "/say", person: "brenna holt"})

      assert slots(slash) == slots(jev)
      assert %Command{verb: :say, who: ^brenna, words: "Good evening, mam"} = slash
    end

    test "/say to <person>: <words> names that person (#1041)", %{
      rows: rows,
      me: me,
      brenna: brenna
    } do
      for {line, words} <- [
            {"/say to brenna holt: who sells ale here?", "who sells ale here?"},
            {"/say to brenna holt, who sells ale here?", "who sells ale here?"},
            {"/say to Brenna Holt: Who sells ale here?", "Who sells ale here?"},
            {"/say to brenna: who sells ale here?", "who sells ale here?"},
            {"/say  to   Brenna   holt :  who sells ale here? ", "who sells ale here?"},
            {"/say to brenna holt:", ""}
          ] do
        assert %Command{verb: :say, who: ^brenna, words: ^words} = from_slash(rows, me, line)
      end
    end

    test "the suffix form /say <words> to <person> still names that person (#1041)", %{
      rows: rows,
      me: me,
      brenna: brenna
    } do
      assert %Command{verb: :say, who: ^brenna, words: "who sells ale here?"} =
               from_slash(rows, me, "/say who sells ale here? to brenna holt")
    end

    test "a leading \"to\" with no person or no colon or comma is words to the room (#1041)", %{
      rows: rows,
      me: me
    } do
      for line <- [
            "/say to the market we go",
            "/say to the market we go: now",
            "/say to nobody here: hello"
          ] do
        assert %Command{verb: :say, who: nil, words: words} = from_slash(rows, me, line)
        assert words == line |> String.replace_prefix("/say ", "") |> String.trim()
      end
    end

    test "the longest leading name wins when two names share a prefix (#1041)", %{
      s: s,
      me: me,
      brenna: brenna
    } do
      s =
        Scenario.seed(s, [
          %{"fact" => "thing", "id" => "brenna_reed", "name" => "Brenna Reed", "kind" => "person"}
        ])

      rows = Scenario.rows(s)

      assert %Command{who: ^brenna, words: "hello"} =
               from_slash(rows, me, "/say to brenna holt: hello")

      assert %Command{who: "brenna_reed", words: "hello"} =
               from_slash(rows, me, "/say to brenna reed, hello")

      marit = Scenario.id(s, "marit_harrow")

      assert %Command{who: ^marit} =
               from_slash(rows, me, "/say to marit harrow: hi")
    end

    test "/go", %{rows: rows, me: me} do
      slash = from_slash(rows, me, "/go market square")
      jev = from_jev(rows, me, "go to the market square", %{verb: "/go", place: "market square"})
      assert slots(slash) == slots(jev)
      assert %Command{verb: :go, where: "market square"} = slash
    end

    test "/ask ... about ...", %{rows: rows, me: me, brenna: brenna} do
      slash = from_slash(rows, me, "/ask brenna holt about osric")

      jev =
        from_jev(rows, me, "ask brenna about osric", %{
          verb: "/ask",
          person: "brenna holt",
          hook: "osric_shares"
        })

      assert slots(slash) == slots(jev)
      assert %Command{verb: :ask, who: ^brenna, about: "osric_shares"} = slash
    end

    test ~s("ok" to an open offer and /accept), %{s: s, me: me, brenna: brenna} do
      s = Scenario.play(s, ["/say what does ale cost? to brenna"])
      rows = Scenario.rows(s)
      slash = from_slash(rows, me, "/accept")
      ok = Read.answer(rows, me, "ok")

      assert %Command{verb: :accept, actor: ^me} = ok
      assert slots(slash) == slots(ok)
      assert brenna
    end
  end

  describe "the time cost" do
    setup do
      s = Scenario.new(:tin_valley)
      %{s: s, id: s.session, me: s.actor}
    end

    defp tick(id), do: Facts.tick(Chronicle.load(id))

    test "a refused command costs no time and books one refusal row", %{id: id, me: me} do
      before = Chronicle.load(id)
      assert {:refused, _} = ChronicleTyped.run(id, me, "/give 2 rations to nobody")
      later = Chronicle.load(id)

      assert Facts.tick(later) == Facts.tick(before)
      assert length(refusals(later)) == length(refusals(before)) + 1
    end

    test "a clarify books nothing and costs no time", %{id: id, me: me} do
      before = Chronicle.load(id)
      assert {:clarify, _} = ChronicleTyped.run(id, me, "/sell")
      assert Chronicle.load(id) == before
    end

    test "a clarify of /pick up carries the verb :pick_up", %{id: id, me: me} do
      assert %{command: %Command{verb: :pick_up}, outcome: {:clarify, _}} =
               Talk.player(id, me, "/pick up")
    end

    test "a booked command costs at least 1 tick", %{id: id, me: me} do
      before = tick(id)
      assert {:said, _} = ChronicleTyped.run(id, me, "/say Hello to brenna")
      assert tick(id) >= before + 1
    end

    test "/go costs the route ticks", %{id: id, me: me} do
      rows = Chronicle.load(id)
      {:ok, command} = Commands.parse({rows, me}, "/go market square")
      {{{:ok, _reply}, new}, _rows} = Chronicle.decide(rows, {:resolve, command})
      [%{payload: %{"ticks" => ticks}} | _] = Enum.filter(new, &(&1.payload["fact"] == "move"))

      before = tick(id)
      assert {:ok, _} = ChronicleTyped.run(id, me, "/go market square")
      assert tick(id) == before + max(ticks, 1)
    end

    test "speech with no command books nothing and costs no time", %{id: id, me: me} do
      before = Chronicle.load(id)

      assert %{command: nil, outcome: :speech} = Talk.player(id, me, "sits by the fire")
      assert Chronicle.load(id) == before
    end
  end

  describe "a word that names nothing" do
    test "is refused with today's reason text" do
      s = Scenario.new(:tin_valley)
      s = Scenario.play(s, ["/give 2 rations to dragon"])
      Scenario.assert_refused(s, "you see no dragon here")

      s = Scenario.play(s, ["/drop dragon"])
      Scenario.assert_refused(s, "you carry no dragon")

      s = Scenario.play(s, ["/go dragon"])
      Scenario.assert_refused(s, "there's no dragon you know of")
    end
  end

  describe "turn_line/3 (#1141)" do
    setup do
      s = Scenario.new(:tin_valley)
      %{s: s, rows: Scenario.rows(s), me: s.actor, brenna: Scenario.id(s, "innkeep")}
    end

    test "free-text /say to an unknown stranger keeps trimmed prose with no /say or name leak", %{
      rows: rows,
      me: me,
      brenna: brenna
    } do
      refute Names.knows?(rows, me, brenna)

      jev =
        from_jev(rows, me, "  Good evening, any rooms free?  ", %{
          verb: "/say",
          person: "brenna holt"
        })

      line = Command.turn_line(rows, jev, "  Good evening, any rooms free?  ")
      assert line == "Good evening, any rooms free?"
      refute line =~ "/say"
      refute String.downcase(line) =~ "brenna"
    end

    test "free-text /say to a known character keeps trimmed prose with no /say prefix", %{
      s: s,
      me: me,
      brenna: brenna
    } do
      s = Scenario.seed(s, [%{"fact" => "knows", "who" => me, "person" => brenna}])
      rows = Scenario.rows(s)
      assert Names.knows?(rows, me, brenna)

      jev = from_jev(rows, me, "Good evening, Brenna.", %{verb: "/say", person: "brenna holt"})
      assert Command.turn_line(rows, jev, "Good evening, Brenna.") == "Good evening, Brenna."
    end

    test "plain dialogue to an unrevealed Hilde Brask echoes player prose with no /say and no Hilde (#1136)",
         %{s: s, me: me} do
      s =
        Scenario.seed(s, [
          %{
            "fact" => "thing",
            "id" => "hilde",
            "name" => "Hilde Brask",
            "kind" => "person",
            "appearance" => "A broad-shouldered smith at the anvil."
          },
          %{"fact" => "at", "thing" => "hilde", "place" => "inn"}
        ])

      rows = Scenario.rows(s)
      refute Names.knows?(rows, me, "hilde")

      jev =
        from_jev(rows, me, "Can you put an edge on this blade?", %{
          verb: "/say",
          person: "hilde brask"
        })

      line = Command.turn_line(rows, jev, "Can you put an edge on this blade?")
      assert line == "Can you put an edge on this blade?"
      refute line =~ "/say"
      refute String.downcase(line) =~ "hilde"
    end

    test "quoted line starting with single quote echoes the player's own words with no /say (#1136)",
         %{rows: rows, me: me} do
      slash = from_slash(rows, me, "/say Good evening to brenna")

      assert Command.turn_line(rows, slash, "/say Good evening to brenna") ==
               "/say Good evening to brenna"

      quoted = "'The silver is yours, Caldern... drift?'"
      quote_say = from_slash(rows, me, quoted)
      line = Command.turn_line(rows, quote_say, quoted)
      assert line == quoted
      refute line =~ "/say"
    end

    test "natural speech classified as /ask echoes the player's own prose with no /ask, raw hook key, or unrevealed name (#1136)",
         %{s: s, rows: rows, me: me, brenna: brenna} do
      refute Names.knows?(rows, me, brenna)

      text = "What can you tell me about Osric's shares?"

      ask =
        from_jev(rows, me, text, %{
          verb: "/ask",
          person: "brenna holt",
          hook: "osric_shares"
        })

      unknown_line = Command.turn_line(rows, ask, text)
      assert unknown_line == text
      refute unknown_line =~ "/ask"
      refute unknown_line =~ "osric_shares"
      refute String.downcase(unknown_line) =~ "brenna"

      s = Scenario.seed(s, [%{"fact" => "knows", "who" => me, "person" => brenna}])
      known_rows = Scenario.rows(s)
      known_line = Command.turn_line(known_rows, ask, text)
      assert known_line == text
      refute known_line =~ "/ask"
      refute known_line =~ "osric_shares"
    end
  end
end
