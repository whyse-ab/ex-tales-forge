defmodule TalesForge.Game.Chronicle.CommandTest do
  # Issue #995: a command is one struct. No test makes a Jev call.
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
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
          hook: "osric_nest"
        })

      assert slots(slash) == slots(jev)
      assert %Command{verb: :ask, who: ^brenna, about: "osric_nest"} = slash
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
end
