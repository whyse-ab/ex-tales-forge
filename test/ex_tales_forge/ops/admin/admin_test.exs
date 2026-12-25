defmodule TalesForge.Ops.AdminTest do
  use TalesForge.DataCase, async: true

  import Ecto.Query
  alias TalesForge.Characters
  alias TalesForge.Characters.People

  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions
  alias TalesForge.Ops.Admin
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall
  alias TalesForge.World.Schemas.FrontInstance

  test "stats returns counts" do
    before = Admin.stats()
    {:ok, session} = Sessions.create_session(%{name: "Stats Test"})
    {:ok, _} = Admin.update_session(session, %{status: "paused"})
    {:ok, _} = Sessions.create_session(%{name: "Stats Test 2"})
    stats = Admin.stats()

    assert stats.sessions == before.sessions + 2
    assert stats.active_sessions == before.active_sessions + 1
    assert stats.npcs > before.npcs
    assert is_integer(stats.turns)
    assert is_integer(stats.scenes)
  end

  test "list_sessions is newest first" do
    {:ok, older} = Sessions.create_session(%{name: "Older"})

    Repo.update_all(from(s in GameSession, where: s.id == ^older.id),
      set: [inserted_at: ~U[2020-01-01 00:00:00Z]]
    )

    {:ok, newer} = Sessions.create_session(%{name: "Newer"})
    age(older, 25)
    age(newer, 25)

    ids = Enum.map(Admin.list_sessions(), & &1.session.id)
    assert Enum.find_index(ids, &(&1 == newer.id)) < Enum.find_index(ids, &(&1 == older.id))
  end

  test "list_sessions includes turn count" do
    {:ok, session} = Sessions.create_session(%{name: "List Test"})
    age(session, 25)

    assert [%{session: %{id: id}, turn_count: 0}] =
             Enum.filter(Admin.list_sessions(), &(&1.session.id == session.id))

    assert id == session.id
  end

  test "list_sessions hides 0-turn games changed in the last 24 hours" do
    stale = game("Stale", 25)
    recent = game("Recent", 2)
    played = game("Played", 48, turns: 1)

    ids = Enum.map(Admin.list_sessions(), & &1.session.id)
    assert stale.id in ids
    assert played.id in ids
    refute recent.id in ids

    now = DateTime.utc_now()
    edge = game("Edge", 0)
    set_updated_at(edge, DateTime.add(now, -24, :hour))
    listed = fn now -> Enum.map(Admin.list_sessions(now: now), & &1.session.id) end
    refute edge.id in listed.(now)
    assert edge.id in listed.(DateTime.add(now, 1, :second))
  end

  test "count_incomplete_games counts only 0-turn games older than 24 hours" do
    game("Stale", 25)
    game("Recent", 2)
    game("Played", 48, turns: 1)

    assert Admin.count_incomplete_games() == 1

    now = DateTime.utc_now()
    edge = game("Edge", 0)
    set_updated_at(edge, DateTime.add(now, -24, :hour))
    assert Admin.count_incomplete_games(now: now) == 1
    assert Admin.count_incomplete_games(now: DateTime.add(now, 1, :second)) == 2
  end

  test "delete_incomplete_games deletes only 0-turn games older than 24 hours" do
    stale = game("Stale", 25)
    recent = game("Recent", 2)
    played = game("Played", 48, turns: 1)

    call =
      Repo.insert!(
        AICall.changeset(%AICall{}, %{
          game_session_id: stale.id,
          purpose: "test",
          model: "test-model",
          status: "ok",
          latency_ms: 1,
          call_type: "llm"
        })
      )

    assert Admin.delete_incomplete_games() == 1

    refute Repo.get(GameSession, stale.id)
    assert Repo.get(GameSession, recent.id)
    assert Repo.get(GameSession, played.id)

    assert Repo.all(
             from(c in Characters.Schemas.GameCharacter, where: c.game_session_id == ^stale.id)
           ) == []

    assert %AICall{game_session_id: nil} = Repo.get!(AICall, call.id)
    assert Admin.count_incomplete_games() == 0
    assert Admin.delete_incomplete_games() == 0
  end

  defp game(name, hours_ago, opts \\ []) do
    {:ok, session} = Sessions.create_session(%{name: name})

    for n <- 1..Keyword.get(opts, :turns, 0)//1, n > 0 do
      Repo.insert!(%TalesForge.Game.Schemas.Turn{
        game_session_id: session.id,
        turn_number: n,
        player_action: "I act #{n}"
      })
    end

    age(session, hours_ago)
    session
  end

  defp age(session, hours_ago) do
    set_updated_at(session, DateTime.add(DateTime.utc_now(), -hours_ago, :hour))
  end

  defp set_updated_at(session, at) do
    at = DateTime.truncate(at, :second)
    Repo.update_all(from(s in GameSession, where: s.id == ^session.id), set: [updated_at: at])
  end

  test "update_session_world_state validates json" do
    {:ok, session} = Sessions.create_session(%{name: "JSON Test"})
    assert {:error, _} = Admin.update_session_world_state(session, "not json")
    assert {:ok, updated} = Admin.update_session_world_state(session, ~s({"location_id": "test"}))
    assert updated.world_state["location_id"] == "test"
  end

  test "update_session_world_state keeps the stored positions when the edited JSON carries them" do
    {:ok, session} = Sessions.create_session(%{name: "Pos Test", adventure_id: "tin_valley"})
    pos = %TalesForge.World.Locations.Position{grid_id: "valley_inn", cell: {9, 0, 0}, facing: :s}
    world = TalesForge.World.Locations.Positions.put(session.world_state, "pc", pos)

    stored =
      session
      |> TalesForge.Game.Schemas.GameSession.changeset(%{world_state: world})
      |> Repo.update!()

    edited = Jason.encode!(%{stored.world_state | "location_id" => "inn_yard"})

    assert {:ok, _} = Admin.update_session_world_state(stored, edited)
    reloaded = Repo.get!(TalesForge.Game.Schemas.GameSession, session.id)
    assert reloaded.world_state["location_id"] == "inn_yard"
    assert TalesForge.World.Locations.Positions.get(reloaded.world_state, "pc") == pos

    assert_raise ArgumentError, ~r/bad stored position/, fn ->
      Admin.update_session_world_state(stored, ~s({"positions": {"pc": {}}}))
    end
  end

  test "delete_session cascades turns and NPCs" do
    {:ok, session} = Sessions.create_session(%{name: "Delete Test"})
    assert length(People.list(session.id)) > 0
    assert :ok = Admin.delete_session(session)
    refute Repo.get(TalesForge.Game.Schemas.GameSession, session.id)
    assert Admin.list_turns(session.id) == []
    assert People.list(session.id) == []
  end

  test "delete_session removes child rows and keeps ai_calls with a NULL session" do
    {:ok, session} = Sessions.create_session(%{name: "Cascade Test"})

    Repo.insert!(
      SessionEvent.changeset(%SessionEvent{}, %{
        game_session_id: session.id,
        kind: "test",
        tick: 1
      })
    )

    call =
      Repo.insert!(
        AICall.changeset(%AICall{}, %{
          game_session_id: session.id,
          purpose: "test",
          model: "test-model",
          status: "ok",
          latency_ms: 1,
          call_type: "llm"
        })
      )

    assert :ok = Admin.delete_session(session)

    for schema <- [Characters.Schemas.GameCharacter, SessionEvent, FrontInstance] do
      assert Repo.all(from r in schema, where: r.game_session_id == ^session.id) == []
    end

    assert %AICall{game_session_id: nil} = Repo.get!(AICall, call.id)
  end

  test "delete_session on an already deleted session is a no-op" do
    {:ok, session} = Sessions.create_session(%{name: "Gone Test"})
    assert :ok = Admin.delete_session(session)
    assert :ok = Admin.delete_session(session)
  end

  test "the admin runtime save writes the NPC's columns and runtime, nothing else" do
    {:ok, session} = Sessions.create_session(%{name: "NPC Form Test"})
    [npc | _] = People.list(session.id)
    json = Jason.encode!(Map.merge(npc.runtime_state, %{"mood" => "wary", "note" => "admin"}))

    assert {:ok, saved} = Admin.update_npc_runtime_state(npc, json)
    assert saved.runtime_state["mood"] == "wary"

    row = Repo.get!(Characters.Schemas.GameCharacter, npc.row.id)
    assert {row.slug, row.mood, row.location_id} == {npc.npc_id, "wary", npc.row.location_id}
    assert row.runtime["note"] == "admin"
    assert row.definition == npc.row.definition

    assert {:error, _} = Admin.update_npc_runtime_state(npc, "not json")
  end

  test "update_npc_runtime_state refuses a copy read before the row changed" do
    {:ok, session} = Sessions.create_session(%{name: "Stale NPC Edit"})
    [npc | _] = People.list(session.id)

    # A turn changes the row after the admin page read it.
    People.update!(npc, Map.put(npc.runtime_state, "note", "turn played"))

    json =
      Jason.encode!(Map.merge(npc.runtime_state, %{"mood" => "wary", "coins" => %{"gold" => 9}}))

    assert {:error, :stale} = Admin.update_npc_runtime_state(npc, json)

    row = People.get(session.id, npc.npc_id).row
    assert row.mood == npc.row.mood

    fresh = People.get(session.id, npc.npc_id)
    assert {:ok, saved} = Admin.update_npc_runtime_state(fresh, json)
    assert saved.runtime_state["mood"] == "wary"
  end

  test "get_npc returns nil for an unknown slug" do
    {:ok, session} = Sessions.create_session(%{name: "NPC Lookup Test"})
    [npc | _] = People.list(session.id)
    assert People.get(session.id, npc.npc_id).row.id == npc.row.id
    assert People.get(session.id, "no_such_npc") == nil
  end

  test "reset_session_npcs reseeds the NPC rows" do
    {:ok, session} = Sessions.create_session(%{name: "Reseed Test"})
    [npc | _] = People.list(session.id)
    People.update!(npc, Map.put(npc.runtime_state, "mood", "broken"))

    assert {:ok, _} = Admin.reset_session_npcs(session)
    refreshed = People.get(session.id, npc.npc_id)
    assert Map.get(refreshed.runtime_state, "mood") != "broken"
    assert TalesForge.Characters.Store.get_by_slug(session.id, "elara_voss")
  end
end
