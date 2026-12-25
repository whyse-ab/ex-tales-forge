defmodule TalesForge.Characters.StoreSyncTest do
  use TalesForge.DataCase, async: true

  import ExUnit.CaptureLog
  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Characters
  alias TalesForge.Characters.People

  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.{Roster, Store}
  alias TalesForge.Game.Actions.MechanicalResolution
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Turn
  alias TalesForge.Game.Resolution
  alias TalesForge.Game.Rules.Actions
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @player Ids.player_id()
  @keeper Ids.keeper_id()

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Sync", adventure_id: "tin_valley"})
    %{session: session}
  end

  defp reload(id), do: Sessions.get_session!(id)

  defp wait_turn(session, rolls) do
    {bundle, _} =
      Intent.resolve_bundle("I sleep", %{"exits" => [], "present_npcs" => []})

    action = Intent.validate_player_action(bundle, %{})

    {:ok, _} =
      Turn.simulate!(
        %Resolution{
          session: session,
          player_action: action,
          handler: Actions.resolve(action),
          mechanical: %MechanicalResolution{outcome: "none"},
          opts: [improvement_rolls: rolls]
        },
        "I sleep"
      )

    reload(session.id)
  end

  defp put_character(session, fun) do
    world = Map.update!(session.world_state, "character", fun)
    session |> GameSession.changeset(%{world_state: world}) |> save_session!()
  end

  describe "double-write after a turn" do
    test "the player character and NPC state reach the characters rows", %{session: session} do
      session =
        put_character(session, fn c ->
          c
          |> Map.update!("skills", &Map.put(&1, "climbing", 3))
          |> Map.put("learning_points", %{"climbing" => 1.0})
          |> Map.put("learning_failures", %{"climbing" => 3})
        end)

      Roster.record_memory(%Roster.Note{
        session_id: session.id,
        npc_id: @keeper,
        summary: "The stranger paid in silver",
        tick: 30
      })

      Relationships.bump(session.id, @keeper, 0.4)

      session = wait_turn(session, %{"climbing" => 11})
      assert get_in(session.world_state, ["character", "skills", "climbing"]) == 4

      elara = Store.get_by_slug(session.id, @player)
      assert elara.skills["climbing"] == 4
      assert elara.learning_points == %{"climbing" => 0.0}
      # Levers set at seeding are not overwritten by the mirror.
      assert elara.maslow_level == "esteem"
      assert elara.controller == "player"

      innkeep = Store.get_by_slug(session.id, @keeper)
      assert_in_delta Relationships.score(innkeep.id, elara.id), 0.40, 0.001

      # The sleep ends the scene, so character memory also writes its own rows;
      # the noted memory is the one under test.
      silver = fn ->
        Enum.filter(Store.list_memories(innkeep), &(&1.text == "The stranger paid in silver"))
      end

      assert [%{tick: 30, kind: "memory"}] = silver.()

      # A second turn adds nothing twice.
      wait_turn(reload(session.id), %{})
      assert length(silver.()) == 1
    end
  end

  describe "write_multi/2" do
    # Coins are on the chronicle (#920); the wounds are a row column.
    defp wounded_session(session, wounds) do
      %{session | world_state: put_in(session.world_state, ["character", "wounds"], wounds)}
    end

    test "the rows are written in the turn's transaction", %{session: session} do
      saved = wounded_session(session, 2)

      assert {:error, :boom, :failed, _} =
               Ecto.Multi.new()
               |> Ecto.Multi.put(:session, saved)
               |> Store.write_multi(Store.cast(session.id))
               |> Ecto.Multi.run(:boom, fn _repo, _ -> {:error, :failed} end)
               |> Repo.transaction()

      # The turn failed, so the row kept its wounds.
      refute Store.get_by_slug(session.id, @player).wounds == 2

      assert {:ok, %{characters: :ok}} =
               Ecto.Multi.new()
               |> Ecto.Multi.put(:session, saved)
               |> Store.write_multi(Store.cast(session.id))
               |> Repo.transaction()

      assert Store.get_by_slug(session.id, @player).wounds == 2
    end

    test "a sheet that doesn't validate skips the write and never fails the turn",
         %{session: session} do
      broken = %{
        session
        | world_state:
            Map.put(session.world_state, "character", %{"id" => @player, "name" => nil})
      }

      log =
        capture_log(fn ->
          assert {:ok, %{characters: :skipped}} =
                   Ecto.Multi.new()
                   |> Ecto.Multi.put(:session, broken)
                   |> Store.write_multi(Store.cast(session.id))
                   |> Repo.transaction()
        end)

      assert log =~ "characters write skipped session=#{session.id} slugs=#{@player}"
      assert Store.get_by_slug(session.id, @player).name == "Elara Hald"
    end
  end

  describe "NPC rows (10f PR 5)" do
    test "an NPC's state is its row: a memory gets its memory row at once", %{session: session} do
      :ok =
        Roster.record_memory(%Roster.Note{
          session_id: session.id,
          npc_id: @keeper,
          summary: "  The stranger paid in silver ",
          tick: 30
        })

      innkeep = Store.get_by_slug(session.id, @keeper)

      assert [%{"summary" => "The stranger paid in silver", "tick" => 30}] =
               innkeep.runtime["memories"]

      assert [%{text: "The stranger paid in silver", tick: 30, kind: "memory", about: []}] =
               Store.list_memories(innkeep)

      {:ok, score} = Relationships.bump(session.id, @keeper, 0.25)
      assert score == 0.25

      assert npc_score(session.id, @keeper) == 0.25
    end

    test "a row from before PR 5 reads its memories from its memory rows", %{session: session} do
      innkeep = Store.get_by_slug(session.id, @keeper)

      innkeep
      |> Characters.Schemas.GameCharacter.changeset(%{
        runtime: Map.delete(innkeep.runtime, "memories")
      })
      |> Repo.update!()

      for {text, tick} <- [{"Second", 12}, {"First", 11}] do
        {:ok, _} = Store.add_memory(innkeep, %{kind: "memory", text: text, tick: tick})
      end

      {:ok, _} = Store.add_memory(innkeep, %{kind: "memory", text: "Long", about: ["x"]})

      assert [%{"summary" => "First", "tick" => 11}, %{"summary" => "Second", "tick" => 12}] =
               People.get(session.id, @keeper).runtime_state["memories"]

      :ok =
        Roster.record_memory(%Roster.Note{
          session_id: session.id,
          npc_id: @keeper,
          summary: "Third",
          tick: 13
        })

      assert ~w(First Second Third) ==
               Enum.map(
                 Store.get_by_slug(session.id, @keeper).runtime["memories"],
                 & &1["summary"]
               )
    end

    test "NPC updates commit or roll back with the turn", %{session: session} do
      assert {:error, :boom, :failed, _} =
               Ecto.Multi.new()
               |> Ecto.Multi.run(:npc, fn _repo, _ ->
                 Relationships.bump(session.id, @keeper, 1.0)
               end)
               |> Ecto.Multi.run(:boom, fn _repo, _ -> {:error, :failed} end)
               |> Repo.transaction()

      assert npc_score(session.id, @keeper) == 0.0
    end

    test "the characters step keeps the NPC updates before it and writes no reaction",
         %{session: session} do
      reaction = %{"emotion" => "wary", "intensity" => 0.4}
      cast = Store.cast(session.id)

      cast =
        put_in(cast[@keeper].runtime, Map.put(cast[@keeper].runtime, "reaction", reaction))

      assert {:ok, _} =
               Ecto.Multi.new()
               |> Ecto.Multi.put(:session, session)
               |> Ecto.Multi.run(:gm, fn _repo, _ ->
                 inst = People.get(session.id, @keeper)
                 {:ok, People.update!(inst, Map.put(inst.runtime_state, "mood", "tired"))}
               end)
               |> Store.write_multi(cast)
               |> Repo.transaction()

      innkeep = Store.get_by_slug(session.id, @keeper)
      assert {innkeep.mood, innkeep.runtime["reaction"]} == {"tired", nil}
      assert Store.cast(session.id)[@keeper].mood == "tired"
    end

    test "the combat profile reads the skills column, not the definition", %{session: session} do
      innkeep = Store.get_by_slug(session.id, @keeper)

      innkeep
      |> Characters.Schemas.GameCharacter.changeset(%{
        skills: %{"brawling" => 77},
        definition: Map.put(innkeep.definition, "skills", %{"brawling" => 3})
      })
      |> Repo.update!()

      assert Roster.combat_profile(session.id, @keeper)["skills"] == %{"brawling" => 77}
    end
  end
end
