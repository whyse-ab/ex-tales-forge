defmodule TalesForge.Game.Chronicle.AskTest do
  @moduledoc """
  `TalesForge.Game.Chronicle.Ask` reads the person of an `/ask` line. The
  turn line hides the name of an unknown stranger (#1141), so the ask finds
  the person by the shown label (`TalesForge.Game.Chronicle.Names.shown/3`).
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Chronicle.Ask
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.Talk.Read
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State
  alias TalesForge.Scenario

  defp turn(s, line, opts \\ []) do
    action = %PlayerAction{overall_intent: line, action: %SingleAction{action_type: :other}}

    State.new(
      {Sessions.get_session!(s.session), 1},
      {line, action},
      Keyword.put_new(opts, :role, :playtest)
    )
  end

  test "keeps player prose in turn_line and resolves an unknown stranger via ask opts (#1136)" do
    s = Scenario.new(:tin_valley)
    rows = Scenario.rows(s)
    brenna = Scenario.id(s, "innkeep")
    refute Names.knows?(rows, s.actor, brenna)

    text = "ask the innkeep about osric"
    answers = %{verb: "/ask", person: "brenna holt", hook: "osric_shares"}
    {:ok, ask} = Read.command({rows, s.actor}, text, answers)
    line = Command.turn_line(rows, ask, text)
    assert line == text
    refute line =~ "/ask"
    refute line =~ "osric_shares"
    refute String.downcase(line) =~ "brenna"

    {read, _turn} =
      Ask.read(turn(s, line, ask: %{"person" => ask.who, "hook" => ask.about}))

    assert read.npc == Session.slug(s.session, brenna)
    assert is_binary(read.hook)
  end

  test "still resolves an explicit /ask slash line by shown label" do
    s = Scenario.new(:tin_valley)
    rows = Scenario.rows(s)
    brenna = Scenario.id(s, "innkeep")
    line = "/ask #{Names.shown(rows, s.actor, brenna)} about osric shares"

    {read, _turn} = Ask.read(turn(s, line))
    assert read.npc == Session.slug(s.session, brenna)
    assert is_binary(read.hook)
  end
end
