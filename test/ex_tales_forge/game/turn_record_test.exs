defmodule TalesForge.Game.TurnRecordTest do
  @moduledoc """
  Card A1b: every turn is recorded. Replays Fredrik's prod game as Gorim
  Stonehand (`test/fixtures/turn_replay/gorim_c716026a.json`): turns 1, 3 and 4
  (unclear) with turn 2 (a buy) between them, then a walk out of the inn and
  back. The GM is stubbed. Checks what the turn writes (the GM prompt, the
  purses, the event turn numbers) and that writing it changes nothing the GM is
  sent.
  """
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Characters.Memory
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Turn
  alias TalesForge.Game.Chronicle
  alias TalesForge.World.Coins
  alias TalesForge.Game.Records
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.TurnRecord
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @fixture Path.expand("../../fixtures/turn_replay/gorim_c716026a.json", __DIR__)
  @env ~w(TURN_STATE_FROM_MECHANICS TURN_APPLY_OUTCOMES TURN_OUTCOME_IN_PROMPT)
  @buy_text "how about both the stew and the bread? I smile - my stomach says there is room for both"

  setup do
    saved = Map.new(@env, &{&1, System.get_env(&1)})
    Enum.each(@env, &System.delete_env/1)

    on_exit(fn ->
      Enum.each(saved, fn
        {key, nil} -> System.delete_env(key)
        {key, value} -> System.put_env(key, value)
      end)

      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    :ok
  end

  test "each turn stores the GM prompt it sent, and the purses after the turn" do
    %{session: session, sent: sent} = play_sequence()

    for {number, {system, user}} <- Enum.with_index(sent, 1) do
      assert %TurnRecord{gm_prompt: %{"messages" => messages}} =
               Records.get(session.id, number)

      assert messages_of(messages, "system") == system, "turn #{number}: system messages"
      assert messages_of(messages, "user") == user, "turn #{number}: user messages"
    end

    innkeep = Repo.get_by!(GameCharacter, game_session_id: session.id, slug: "innkeep")
    record = Records.get(session.id, length(sent))

    assert record.npc_purses["innkeep"] == %{
             "location_id" => innkeep.location_id,
             "coins" =>
               Coins.add_coins(%{}, Chronicle.purse(Chronicle.load(session.id), innkeep.id))
           }

    assert map_size(record.npc_purses) > 5
  end

  test "turns 2 to 4 share a tick, and their events tell the turns apart" do
    %{session: session} = play_sequence()

    events =
      Repo.all(
        from(e in SessionEvent,
          where: e.game_session_id == ^session.id and e.kind in ["turn.outcome", "gm_reasoning"],
          order_by: [asc: e.turn_number, asc: e.inserted_at],
          select: {e.kind, e.turn_number, e.tick}
        )
      )

    ticks = for {"turn.outcome", n, tick} <- events, n in 2..4, do: tick
    assert [tick, tick, tick] = ticks

    for kind <- ["turn.outcome", "gm_reasoning"] do
      assert for({^kind, n, _} <- events, n in 1..4, do: n) == [1, 2, 3, 4], kind
    end

    # The chronicle writes its own rows (#920), outside the turns.
    refute Repo.exists?(
             from(e in SessionEvent,
               where:
                 e.game_session_id == ^session.id and is_nil(e.turn_number) and
                   e.kind not in ["chronicle.fact", "chronicle.refusal"]
             )
           )
  end

  test "an outcome event never becomes an NPC memory" do
    %{session: session} = play_sequence()

    kinds =
      Repo.all(
        from(m in Memory.Entry,
          join: e in SessionEvent,
          on: e.id == m.session_event_id,
          join: c in assoc(m, :character),
          where: c.game_session_id == ^session.id,
          select: e.kind
        )
      )

    refute "turn.outcome" in kinds
  end

  test "the GM is sent the same bytes whether or not the turn records" do
    %{sent: recorded} = play_sequence()
    %{sent: bare} = play_sequence(after_turn: &delete_records/1)

    assert Enum.map(recorded, &same_order/1) == Enum.map(bare, &same_order/1)
  end

  test "writing a turn record twice leaves one row, with the later prompt" do
    %{session: session} = play_sequence()

    for text <- ["first", "again"] do
      store = %{
        session: session,
        number: 2,
        ctx: %{gm_prompt: [%{role: "system", content: text}]}
      }

      assert {:ok, %{turn_record: %TurnRecord{}}} =
               Ecto.Multi.new() |> Records.multi_upsert(store) |> Repo.transaction()
    end

    assert Repo.aggregate(
             from(r in TurnRecord, where: r.game_session_id == ^session.id and r.turn_number == 2),
             :count
           ) == 1

    assert Records.get(session.id, 2).gm_prompt == %{
             "messages" => [%{"role" => "system", "content" => "again"}]
           }
  end

  # Plays turns 1 to 4 of the Gorim session, then out of the inn and back in
  # (`move`, which ends the inn scene). Returns the session and the `{system,
  # user}` messages the GM got each turn. `:after_turn` runs after each turn.
  defp play_sequence(opts \\ []) do
    after_turn = Keyword.get(opts, :after_turn, fn _session -> :ok end)
    System.put_env("LLM_PROVIDER", "mock")
    System.delete_env("XAI_API_KEY")
    fixture = @fixture |> File.read!() |> Jason.decode!()
    session = session(fixture)

    sent =
      for {text, action, narrative} <- steps(fixture) do
        stub_gm(narrative)
        assert {:ok, _} = Turn.run(session.id, {text, action})
        assert_received {:gm_sent, sent}
        after_turn.(session)
        sent
      end

    %{session: session, sent: sent}
  end

  defp steps(fixture) do
    recorded = Map.new(fixture["turns"], &{&1["turn"], &1})

    from_fixture = fn n ->
      {recorded[n]["text"], recorded[n]["player_action"], recorded[n]["recorded_narrative"]}
    end

    buy = %{
      "overall_intent" => @buy_text,
      "action" => %{"action_type" => "buy", "target" => "innkeep", "parameters" => %{}},
      "deferred_actions" => [],
      "confidence" => 0.9
    }

    [
      from_fixture.(1),
      {@buy_text, buy, "Brenna quotes seven copper for the stew and the bread."},
      from_fixture.(3),
      from_fixture.(4),
      {"I go to the yard", move("inn_yard"), "You step out into the yard."},
      {"I go back in", move("valley_inn"), "You step back into the warm inn."}
    ]
  end

  defp move(to) do
    %{
      "overall_intent" => "go to #{to}",
      "action" => %{"action_type" => "move", "target" => to, "parameters" => %{}},
      "deferred_actions" => [],
      "confidence" => 0.9
    }
  end

  defp stub_gm(narrative) do
    test_pid = self()

    stub_llm(fn
      :gm, user, system ->
        send(test_pid, {:gm_sent, {system, user}})
        %{"narrative" => narrative}

      _kind, _user, _system ->
        :default
    end)
  end

  # `Memory.Log.recall/3` sorts by weight and tick only, so memories that tie come
  # back in any order, with or without recording. Sort each run of them.
  defp same_order({system, user}),
    do: {system, user |> String.split("\n") |> sort_runs() |> Enum.join("\n")}

  defp sort_runs(lines) do
    lines
    |> Enum.chunk_by(&String.contains?(&1, " remembers: "))
    |> Enum.flat_map(fn run ->
      if String.contains?(hd(run), " remembers: "), do: Enum.sort(run), else: run
    end)
  end

  defp messages_of(messages, role),
    do: messages |> Enum.filter(&(&1["role"] == role)) |> Enum.map_join("\n", & &1["content"])

  defp delete_records(session) do
    Repo.delete_all(from(r in TurnRecord, where: r.game_session_id == ^session.id))

    Repo.delete_all(
      from(e in SessionEvent,
        where: e.game_session_id == ^session.id and e.kind == "turn.outcome"
      )
    )
  end

  defp session(fixture) do
    {:ok, session} =
      Sessions.create_session(%{name: "Gorim record", adventure_id: fixture["adventure_id"]})

    session = Sessions.get_session!(session.id)
    start = fixture["start"]

    character =
      session.world_state["character"]
      |> Map.merge(%{
        "coins" => start["coins"],
        "inventory" => start["inventory"],
        "location_id" => fixture["location_id"]
      })

    world =
      Map.merge(session.world_state, %{
        "character" => character,
        "location_id" => fixture["location_id"]
      })

    session |> GameSession.changeset(%{world_state: world}) |> save_session!()
  end
end
