defmodule TalesForge.Game.Chronicle.LeaveWayOutTest do
  @moduledoc """
  Issue #1274: free text whose own action leaves the current place goes out
  through the way out, like `/go out`. The Jev stub reads every line as
  `/say`, so the tests prove that Elixir decides the leave.
  """
  # async: false - sets global Application env keys for TalkStub and the LLM stub
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Sessions

  @features Ids.game_features()

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Leave", adventure_id: "tin_valley"})
    id = session.id
    _ = Chronicle.run(id, :start)

    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")

      for key <- [:chronicle_talk_reads, :chronicle_talk_lines],
          do: Application.delete_env(:ex_tales_forge, key)
    end)

    stub_llm(fn _kind, _user, _system -> :default end)
    me = Chronicle.Cast.player(id)
    assert Facts.place(rows(id), me) == Ids.start_place_id()
    %{id: id, me: me}
  end

  defp rows(id), do: Chronicle.load(id)
  defp place(id, me), do: Facts.place(rows(id), me)
  defp facts(id, fact), do: for(r <- rows(id), r.payload["fact"] == fact, do: r.payload)

  defp turns(id),
    do:
      Repo.aggregate(
        from(t in TalesForge.Game.Schemas.Turn, where: t.game_session_id == ^id),
        :count
      )

  defp say_read(text),
    do:
      Application.put_env(
        :ex_tales_forge,
        :chronicle_talk_reads,
        Map.put(Application.get_env(:ex_tales_forge, :chronicle_talk_reads, %{}), text, %{
          verb: "/say"
        })
      )

  defp submit(id, text) do
    unless String.starts_with?(text, "/"), do: say_read(text)
    Sessions.submit_message(id, text)
  end

  defp story(id) do
    Sessions.get_session!(id)
    |> Repo.preload([:turns, :scenes])
    |> Sessions.transcript()
    |> inspect(limit: :infinity, pretty: false)
  end

  defp assert_left_to_enclosing(id, me, before_moves) do
    enclosing = Ids.parent_place_id(Ids.start_place_id())
    assert place(id, me) == enclosing
    moves = facts(id, "move") |> Enum.drop(before_moves)
    assert [%{"who" => ^me, "to" => ^enclosing}] = moves
    assert List.last(facts(id, "at"))["place"] == enclosing
    assert story(id) =~ "You go to #{Ids.place_name(enclosing, @features)}."
  end

  test "quoted words with a walk towards the door leave through the way out", %{id: id, me: me} do
    n = length(facts(id, "move"))

    assert {:ok, %{status: :chronicle}} =
             submit(
               id,
               ~s("That's it! I'm leaving!" I say as I start making my way towards the door)
             )

    assert_left_to_enclosing(id, me, n)
  end

  test "quoted words with leaving the tavern leave through the way out", %{id: id, me: me} do
    n = length(facts(id, "move"))

    assert {:ok, %{status: :chronicle}} =
             submit(id, ~s("Bye!" I say as I leave the tavern and go on my own adventure))

    assert_left_to_enclosing(id, me, n)
  end

  test "a bare I'm leaving leaves through the way out", %{id: id, me: me} do
    n = length(facts(id, "move"))
    assert {:ok, %{status: :chronicle}} = submit(id, "I'm leaving!")
    assert_left_to_enclosing(id, me, n)
  end

  test "words that only speak about leaving later stay speech and play a turn", %{id: id, me: me} do
    before_turns = turns(id)
    assert {:ok, %{status: :processing}} = submit(id, "My worth is 2 gold and I can leave today.")
    assert place(id, me) == Ids.start_place_id()
    assert turns(id) == before_turns + 1
  end

  test "walking to a spot inside the place changes no place", %{id: id, me: me} do
    submit(id, "I walk to the hearth")
    assert place(id, me) == Ids.start_place_id()
  end

  test "a leave that names another place keeps that place, as today", %{id: id, me: me} do
    other = Ids.sibling_place_id()
    text = "I leave the tavern and go to " <> Ids.place_name(other, @features)
    assert {:ok, %{status: :processing}} = submit(id, text)
    assert place(id, me) == Ids.start_place_id()

    name = Ids.place_name(other, @features)
    Application.put_env(:ex_tales_forge, :chronicle_talk_reads, %{text => "/go " <> name})
    assert {:ok, %{status: :chronicle}} = Sessions.submit_message(id, text)
    assert place(id, me) == other
  end

  test "with no way out and two or more routes, a leave asks which route", %{id: id, me: me} do
    region = Ids.parent_place_id(Ids.parent_place_id(Ids.start_place_id()))
    assert {:ok, _} = submit(id, "/go " <> Ids.place_name(region, @features))
    assert place(id, me) == region

    world = Facts.world(rows(id))
    assert Movement.way_out(world, region) == nil
    routes = Movement.exits(world, region)
    assert length(routes) >= 2

    moves = length(facts(id, "move"))
    tick = Facts.tick(rows(id))

    assert {:ok, %{status: :chronicle, said: said}} = submit(id, "I leave")
    assert {:clarify, %{question: question}} = said.outcome
    for route <- routes, do: assert(question =~ Movement.name(world, route))
    assert said.prose == question
    assert length(facts(id, "move")) == moves
    assert Facts.tick(rows(id)) == tick
    assert place(id, me) == region
  end

  test "/go out still goes to the enclosing place", %{id: id, me: me} do
    assert {:ok, %{status: :chronicle}} = submit(id, "/go out")
    assert place(id, me) == Ids.parent_place_id(Ids.start_place_id())
  end
end
