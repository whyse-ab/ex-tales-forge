defmodule TalesForge.Game.Chronicle.CompoundTravelTest do
  # Issue #1202: a compound turn that names another place and an action for a
  # character who is not here goes to the named place first.
  # The adapter is TalesForge.Game.Chronicle.TalkStub: no model call.
  # async: false - sets global Application env keys for TalkStub
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Sessions

  @text "I take the slip and pins, and head back to the Valley Inn to put them in front of Marit Harrow."
  @answers %{
    verb: "/give",
    person: nil,
    place: "Valley Inn",
    item: "Stamped Guild tally slip"
  }

  setup do
    {:ok, session} =
      Sessions.create_session(%{name: "Compound travel", adventure_id: "tin_valley"})

    me = Cast.player(session.id)
    Application.put_env(:ex_tales_forge, :chronicle_talk_pid, self())

    on_exit(fn ->
      for key <- [:chronicle_talk_pid, :chronicle_talk_reads, :chronicle_talk_lines],
          do: Application.delete_env(:ex_tales_forge, key)
    end)

    %{id: session.id, me: me}
  end

  defp rows(id), do: Chronicle.load(id)
  defp place(id, me), do: Facts.place(rows(id), me)

  defp at_square(id, me) do
    assert %{outcome: {:ok, _}} = Talk.player(id, me, "/go market square")
    assert place(id, me) == "market_square"
  end

  # Lem Drury leaves the square, so Osric Vane is the one other character here
  # and the fallback character of the menu.
  defp only_osric(id) do
    lem =
      Repo.one!(
        from c in TalesForge.Characters.Schemas.GameCharacter,
          where: c.game_session_id == ^id and c.slug == "lem_drury",
          select: c.id
      )

    assert %{outcome: {:ok, _}} = Talk.player(id, lem, "/go valley inn")
    menu = Allowed.commands(rows(id), Cast.player(id))
    assert menu.person == "osric vane"
  end

  defp built(id, me, answers, text \\ @text) do
    rows = rows(id)
    Command.FromAnswers.build({rows, me, Allowed.commands(rows, me)}, text, answers)
  end

  defp read(answers, text \\ @text),
    do: Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{text => answers})

  describe "compound travel and give" do
    test "with two other characters here, the turn goes to the Valley Inn", %{id: id, me: me} do
      at_square(id, me)
      assert Allowed.commands(rows(id), me).person == nil

      assert {:ok, %Command{verb: :go, where: "Valley Inn"}} = built(id, me, @answers)

      read(@answers)
      said = Talk.player(id, me, @text)
      assert %Command{verb: :go} = said.command
      assert {:ok, _} = said.outcome
      assert place(id, me) == "valley_inn"
    end

    test "with one other character here, the turn goes to the Valley Inn, not to that character",
         %{id: id, me: me} do
      at_square(id, me)
      only_osric(id)

      assert {:ok, %Command{verb: :go, where: "Valley Inn"}} = built(id, me, @answers)

      read(@answers)
      said = Talk.player(id, me, @text)
      assert %Command{verb: :go} = said.command
      assert {:ok, _} = said.outcome
      assert place(id, me) == "valley_inn"
    end
  end

  describe "control cases" do
    test "/give with no character and no place is a clarify", %{id: id, me: me} do
      at_square(id, me)
      answers = %{@answers | place: nil}

      assert {:clarify, %{verb: "give", argument: :person, problem: :missing}} =
               built(id, me, answers)

      read(answers)
      assert %{outcome: {:clarify, _}} = Talk.player(id, me, @text)
      assert place(id, me) == "market_square"
    end

    # The text asks to travel ("head back to"), so #1249 routes to /go even
    # though Jev answers a character who is here.
    test "/give to a character here builds /go when the text asks to travel", %{id: id, me: me} do
      at_square(id, me)

      assert {:ok, %Command{verb: :go, where: "Valley Inn"}} =
               built(id, me, %{@answers | person: "Osric Vane"})
    end

    test "/give with the current place named behaves as before", %{id: id, me: me} do
      at_square(id, me)
      answers = %{@answers | place: "Market Square"}

      assert {:clarify, %{verb: "give", argument: :person, problem: :missing}} =
               built(id, me, answers)

      only_osric(id)
      assert {:ok, %Command{verb: :give}} = built(id, me, answers)
    end
  end

  describe "explicit travel while the named character is here (#1249)" do
    @smithy "go to the smithy and ask Osric about the ledger"

    test "\"go to the smithy and ask Osric about the ledger\" goes to Brask's forge", %{
      id: id,
      me: me
    } do
      at_square(id, me)
      answers = %{verb: "/say", person: "Osric Vane", place: "the smithy"}

      assert {:ok, %Command{verb: :go, where: "the smithy"}} = built(id, me, answers, @smithy)

      read(answers, @smithy)
      said = Talk.player(id, me, @smithy)
      assert %Command{verb: :go} = said.command
      assert {:ok, _} = said.outcome
      assert place(id, me) == "smithy"
    end

    test "\"ask Osric about the smithy\" stays /say in Market Square", %{id: id, me: me} do
      at_square(id, me)
      text = "ask Osric about the smithy"
      answers = %{verb: "/say", person: "Osric Vane", place: "the smithy"}

      assert {:ok, %Command{verb: :say}} = built(id, me, answers, text)

      read(answers, text)
      said = Talk.player(id, me, text)
      assert %Command{verb: :say} = said.command
      assert place(id, me) == "market_square"
    end

    test "\"give Osric the letter from the Valley Inn\" stays /give in Market Square", %{
      id: id,
      me: me
    } do
      at_square(id, me)
      text = "give Osric the letter from the Valley Inn"
      answers = %{verb: "/give", person: "Osric Vane", place: "Valley Inn", item: "letter"}

      assert {:ok, %Command{verb: :give}} = built(id, me, answers, text)

      read(answers, text)
      said = Talk.player(id, me, text)
      assert %Command{verb: :give} = said.command
      assert place(id, me) == "market_square"
    end

    test "travel phrasing that names the current place stays /say", %{id: id, me: me} do
      at_square(id, me)
      text = "go to Market Square and ask Osric about the ledger"
      answers = %{verb: "/say", person: "Osric Vane", place: "Market Square"}

      assert {:ok, %Command{verb: :say}} = built(id, me, answers, text)

      read(answers, text)
      said = Talk.player(id, me, text)
      assert %Command{verb: :say} = said.command
      assert place(id, me) == "market_square"
    end
  end
end
