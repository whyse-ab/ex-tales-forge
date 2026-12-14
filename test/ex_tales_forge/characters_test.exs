defmodule TalesForge.CharactersTest do
  @moduledoc """
  The public functions of `TalesForge.Characters` that hold moved logic give
  the same result as the internal calls that the callers made before.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Characters
  alias TalesForge.Characters.{Bookmarks, Initiative, Memory, Moment, Roster, Seeding, Store}
  alias TalesForge.Turn.Sessions
  alias TalesForge.Repo
  alias TalesForge.Turn.Schemas.GameSession
  alias TalesForge.Turn.Schemas.SessionEvent
  alias TalesForge.Turn.Schemas.Turn
  alias TalesForge.World.Fronts

  defp session(name) do
    {:ok, session} = Sessions.create_session(%{name: name, adventure_id: "tin_valley"})
    session
  end

  # A session row with the world of `from` and no characters yet.
  defp bare(from) do
    Repo.insert!(%GameSession{name: "Bare", status: "active", world_state: from.world_state})
  end

  # The row fields that do not depend on the session id: the derived
  # defaults are seeded per session.
  defp rows(session_id) do
    session_id
    |> Store.list_for_session()
    |> Enum.map(&Map.take(&1, [:slug, :controller, :location_id, :mood, :origin]))
  end

  defp front_ids(session_id), do: session_id |> Fronts.list_all() |> Enum.map(& &1.front_id)

  defp ops(multi),
    do: multi |> Ecto.Multi.to_list() |> Enum.map(fn {k, op} -> {k, elem(op, 0)} end)

  defp lamp(session_id) do
    Repo.insert!(%SessionEvent{
      game_session_id: session_id,
      kind: "player.noticed",
      actor: "player",
      player_aware: true,
      tick: 5,
      location_id: "inn",
      payload: %{"item" => "lamp"}
    })
  end

  defp at_inn(session_id) do
    chars = Store.list_for_session(session_id)
    Enum.each(chars, &(&1 |> Ecto.Changeset.change(location_id: "inn") |> Repo.update!()))
    pc = Enum.find(chars, &(&1.controller != "gm"))
    lamp(session_id)
    travel = [%{"kind" => "player.travel", "payload" => %{"from" => "inn", "to" => "square"}}]
    %{session_id: session_id, turn_number: 1, actor: pc.slug, events: travel, world: %{}}
  end

  describe "seed_session/2" do
    test "seeds the NPCs, the fronts, the world and the player character as the old steps did" do
      from = session("Seed")
      old = bare(from)
      new = bare(from)

      :ok = Seeding.seed_session(old)
      :ok = Fronts.seed_session(old)
      {:ok, old} = Roster.refresh_session_world_state(old)
      :ok = Store.seed_session(old, %{})

      assert {:ok, new} = Characters.seed_session(new, %{})
      assert new.world_state["present_npcs"] == old.world_state["present_npcs"]
      assert rows(new.id) == rows(old.id)
      assert Enum.any?(rows(new.id), &(&1.controller == "player"))
      assert front_ids(new.id) == front_ids(old.id)
      assert front_ids(new.id) != []
    end

    test "with npcs_only, seeds the NPCs and the world, and no player character" do
      from = session("Seed NPCs")
      old = bare(from)
      new = bare(from)

      :ok = Seeding.seed_session(old)
      {:ok, old} = Roster.refresh_session_world_state(old)

      assert {:ok, new} = Characters.seed_session(new, npcs_only: true)
      assert new.world_state["present_npcs"] == old.world_state["present_npcs"]
      assert rows(new.id) == rows(old.id)
      refute Enum.any?(rows(new.id), &(&1.controller == "player"))
      assert front_ids(new.id) == []
    end
  end

  describe "persist_turn/2" do
    test "adds the same steps as the old chain, in the same order" do
      s = session("Persist")
      sim = %{people: Initiative.sim_people(s.id)}
      cast = Store.cast(s.id)
      events = [%{"kind" => "player.travel", "payload" => %{"from" => "inn", "to" => "square"}}]

      [trader | _] =
        s.id |> Roster.traders(Enum.map(Characters.list(s.id), & &1.npc_id)) |> Map.values()

      old =
        Ecto.Multi.new()
        |> Initiative.persist_tick_multi(s.id, sim)
        |> Store.write_multi(cast)
        |> Ecto.Multi.run(:traders, fn _, _ -> {:ok, Roster.put_inventories(s.id, [trader])} end)
        |> Store.end_scene_multi(Memory.Log.scene_end(events))

      turn = %{session_id: s.id, sim: sim, events: events, cast: cast, traders: [trader]}
      new = Characters.persist_turn(Ecto.Multi.new(), turn)

      assert ops(new) == ops(old)
      assert ops(new) |> Enum.map(&elem(&1, 0)) |> Enum.member?(:scene_characters)

      assert {:ok, %{characters: _, traders: :ok}} =
               Ecto.Multi.new()
               |> Ecto.Multi.put(:session, s)
               |> Ecto.Multi.append(new)
               |> Repo.transaction()
    end

    test "without cast or traders, reads the cast and adds no traders step" do
      s = session("Persist plain")
      turn = %{session_id: s.id, sim: %{}, events: []}

      old = Store.write_multi(Ecto.Multi.new(), Store.cast(s.id))
      new = Characters.persist_turn(Ecto.Multi.new(), turn)

      assert ops(new) == ops(old)
    end
  end

  describe "after_turn/1 and recall_for_prompt/3" do
    test "write the same memories and read the same prompt section as the old calls" do
      old = session("Memory old")
      new = session("Memory new")

      old_moment = at_inn(old.id)
      assert :ok = Memory.Log.on_turn(struct!(Moment, old_moment))
      assert :ok = Characters.after_turn(at_inn(new.id))

      overview = fn id ->
        Enum.map(
          Memory.Log.overview(id),
          &Map.take(&1, [:slug, :interests, :working, :short, :long])
        )
      end

      assert overview.(new.id) == overview.(old.id)
      assert Enum.any?(overview.(new.id), &(&1.short > 0))

      world = %{"location_id" => "inn"}
      present = old.id |> Characters.list() |> Enum.map(& &1.npc_id)

      expected =
        old.id
        |> Memory.Log.recall_for_scene(present, Memory.Log.scene_about(world))
        |> Memory.Log.section()

      assert is_binary(expected)
      assert Characters.recall_for_prompt(old.id, world, present) == expected
      assert Characters.recall_for_prompt(old.id, world, []) == nil
    end
  end

  describe "bookmarks/1" do
    test "gives the character, its marked turns and its list, as the three old calls" do
      s = session("Marks")

      turn =
        Repo.insert!(%Turn{
          game_session_id: s.id,
          turn_number: 1,
          player_action: "Look",
          narrative: "A door."
        })

      cid = Bookmarks.character_id(s.id)
      assert {:ok, :added, _turn, list} = Characters.toggle_bookmark(cid, turn.id)
      assert list == Bookmarks.list(cid)

      assert Characters.bookmarks(s.id) == {cid, Bookmarks.marked_ids(cid), Bookmarks.list(cid)}
      assert {:ok, %Turn{}} = Characters.bookmark(cid, turn.id)
      assert Characters.bookmarks(Ecto.UUID.generate()) == {nil, MapSet.new(), []}
    end
  end
end
