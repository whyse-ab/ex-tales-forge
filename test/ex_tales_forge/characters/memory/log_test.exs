defmodule TalesForge.Characters.Memory.LogTest do
  use TalesForge.DataCase, async: true

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Characters
  alias TalesForge.Characters.{Memory, Moment, Store}
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @keeper Ids.keeper_id()

  doctest Memory.Log

  test "a pack interests list replaces the defaults" do
    c = %Characters.Schemas.GameCharacter{
      definition: %{"interests" => ["ore"]},
      ocean: nil,
      concerns: []
    }

    assert Memory.Log.interests(c) == ["ore"]
  end

  test "scene end: travel gives the place left, a long rest the place of rest" do
    assert Memory.Log.scene_end([%{"kind" => "player.travel", "payload" => %{"from" => "inn"}}]) ==
             "inn"

    rest = %{"kind" => "time.passed", "location_id" => "inn", "payload" => %{"delta_ticks" => 40}}
    assert Memory.Log.scene_end([rest]) == "inn"
    short = put_in(rest, ["payload", "delta_ticks"], 1)
    assert Memory.Log.scene_end([short]) == nil
  end

  test "scene end writes short-term rows once, and recall finds them by association" do
    {:ok, session} = Sessions.create_session(%{name: "Mem", adventure_id: "tin_valley"})
    [pc | _] = Store.list_for_session(session.id) |> Enum.filter(&(&1.controller != "gm"))

    Repo.insert!(%SessionEvent{
      game_session_id: session.id,
      kind: "player.noticed",
      actor: "player",
      player_aware: true,
      tick: 5,
      location_id: "inn",
      payload: %{"item" => "lamp"}
    })

    travel = [%{"kind" => "player.travel", "payload" => %{"from" => "inn", "to" => "square"}}]
    moment = %Moment{session_id: session.id, events: travel, actor: pc.slug}
    assert :ok = Memory.Log.on_turn(moment)
    assert :ok = Memory.Log.on_turn(moment)

    pc = Repo.reload!(pc)
    [row] = Store.list_memories(pc)
    assert row.tier == "short"
    assert "lamp" in row.about
    assert [_] = Memory.Log.recall(pc, ["lamp"])
    assert [] = Memory.Log.recall(pc, ["nothing"])
    assert Enum.any?(Memory.Log.overview(session.id), &(&1.short == 1))
  end

  # Refactor 10e: who remembers comes from the turn's actor and the place,
  # never from who controls a character.
  test "the actor remembers what it saw wherever it went; the people there remember everything" do
    {:ok, session} = Sessions.create_session(%{name: "Mem actor", adventure_id: "tin_valley"})
    chars = Store.list_for_session(session.id)
    actor = Enum.find(chars, &(&1.slug == get_in(session.world_state, ["character", "id"])))
    [here, away | _] = Enum.reject(chars, &(&1.slug == actor.slug))

    here |> Ecto.Changeset.change(location_id: "inn") |> Repo.update!()
    away |> Ecto.Changeset.change(location_id: "square") |> Repo.update!()
    actor |> Ecto.Changeset.change(location_id: "square") |> Repo.update!()

    for {kind, aware?} <- [{"player.noticed", true}, {"npc.whisper", false}] do
      Repo.insert!(%SessionEvent{
        game_session_id: session.id,
        kind: kind,
        actor: "someone",
        player_aware: aware?,
        tick: 5,
        location_id: "inn",
        payload: %{"item" => "lamp"}
      })
    end

    travel = [%{"kind" => "player.travel", "payload" => %{"from" => "inn", "to" => "square"}}]

    assert :ok =
             Memory.Log.on_turn(%Moment{
               session_id: session.id,
               events: travel,
               actor: actor.slug
             })

    kinds = fn c -> c |> Repo.reload!() |> Store.list_memories() |> Enum.map(& &1.text) end
    assert [noticed] = kinds.(actor)
    assert noticed =~ "player.noticed"
    assert length(kinds.(here)) == 2
    assert kinds.(away) == []
  end

  # Recall keeps 5 rows. Rows that tie on weight and tick come back by text,
  # so two sessions with the same memories send the GM the same rows.
  test "recall breaks ties on weight and tick by text" do
    {:ok, session} = Sessions.create_session(%{name: "Mem ties", adventure_id: "tin_valley"})
    pc = Store.get_by_slug(session.id, @keeper)

    for text <- ~w(f d b e a c) do
      %Memory.Entry{}
      |> Memory.Entry.changeset(%{
        character_id: pc.id,
        kind: "memory",
        tier: "short",
        text: text,
        tick: 7,
        weight: 1.0,
        about: ["lamp"]
      })
      |> Repo.insert!()
    end

    assert Enum.map(Memory.Log.recall(pc, ["lamp"]), & &1.text) == ~w(a b c d e)
  end
end
