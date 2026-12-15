defmodule TalesForge.Game.SceneProcessorTest do
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.Game.Processor.Scene, as: SceneProcessor
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo
  alias TalesForge.Workers.ProcessScene
  alias TalesForge.World.Schemas.Scene

  test "create_session opens with a scene before player can act" do
    assert {:ok, session} = Sessions.create_session(%{name: "Scene Test"})

    scene =
      Scene
      |> Repo.get_by(game_session_id: session.id, location_id: "weary_pilgrim")

    assert scene
    assert scene.narrative != ""

    session = Sessions.get_session!(session.id)
    assert session.world_state["last_scene_location"] == "weary_pilgrim"
    refute SceneProcessor.needs_scene?(session.world_state)
  end

  test "submit_message works after the opening scene" do
    assert {:ok, session} = Sessions.create_session(%{name: "Scene Then Turn"})

    assert {:ok, %{status: :processing}} =
             Sessions.submit_message(session.id, "look around the tavern")

    turn =
      Turn
      |> Repo.get_by(game_session_id: session.id, turn_number: 1)

    assert turn
    assert turn.player_action == "look around the tavern"
  end

  test "a finished scene job does not block the next scene for the session" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      args = %{session_id: Ecto.UUID.generate()}
      {:ok, first} = Oban.insert(ProcessScene.new(args))
      assert {:ok, %{conflict?: true}} = Oban.insert(ProcessScene.new(args))

      Repo.update_all(from(j in Oban.Job, where: j.id == ^first.id), set: [state: "completed"])
      assert {:ok, %{conflict?: false}} = Oban.insert(ProcessScene.new(args))
    end)
  end

  test "/go narrates the arrival: no arrival scene follows" do
    assert {:ok, session} = Sessions.create_session(%{name: "Travel Scene"})

    me = TalesForge.Game.Chronicle.Cast.player(session.id)

    assert %{outcome: {:ok, _}} =
             TalesForge.Game.slash_command(session.id, me, "/go crossroads square")

    session = Sessions.get_session!(session.id)
    assert session.world_state["location_id"] == "crossroads_square"
    refute SceneProcessor.needs_scene?(session.world_state)
    assert {:ok, :scene_ready} = Sessions.ensure_scene(session)
    refute Repo.get_by(Scene, game_session_id: session.id, location_id: "crossroads_square")
  end
end
