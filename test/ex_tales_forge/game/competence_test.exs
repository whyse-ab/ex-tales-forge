defmodule TalesForge.Game.CompetenceTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.Prompt.Files
  alias TalesForge.Game.ActionHandler
  alias TalesForge.Game.Board
  alias TalesForge.Game.Context
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Processor
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Structs.MechanicalResolution
  alias TalesForge.Game.Structs.PlayerAction
  alias TalesForge.Ops.Playtest.Growth
  alias TalesForge.Repo

  setup do
    {:ok, session} =
      Sessions.create_session(%{name: "LP Competence", adventure_id: "tin_valley"})

    %{session: session}
  end

  describe "default variant: banked LP of a sleep skill are resolved on a long rest" do
    test "sleep rolls until the first success, then the skill's LP are gone", %{
      session: session
    } do
      session = seed_lp(session, 3.0, "tracking")

      {_session, turn, _payload} =
        wait_sim(session, "I sleep", %{"tracking" => [15, {51, 5}, {100, 5}]})

      session = reload(session.id)
      assert get_in(session.world_state, ["character", "skills", "tracking"]) == 20
      assert get_in(session.world_state, ["character", "learning_points", "tracking"]) == 0.0

      assert [
               %{"skill" => "tracking", "roll" => 15, "raw_skill" => 15, "improved" => false},
               %{"skill" => "tracking", "roll" => 51, "raw_skill" => 15, "improved" => true}
             ] = turn.mechanical_resolution["improvements"]

      assert Enum.all?(turn.mechanical_resolution["improvements"], &(&1["lp_spent"] == 1))
      assert List.last(turn.mechanical_resolution["improvements"])["lp_cleared"] == 1
    end

    test "a night of failed rolls leaves nothing for the next night", %{session: session} do
      session = seed_lp(session, 2.0, "tracking")
      {_s, _turn, _p} = wait_sim(session, "I sleep", %{"tracking" => [5, 10]})

      session = reload(session.id)
      assert get_in(session.world_state, ["character", "skills", "tracking"]) == 15
      assert get_in(session.world_state, ["character", "learning_points", "tracking"]) == 0.0

      {_s, again, _p} = wait_sim(session, "I sleep", %{"tracking" => {100, 5}})
      assert again.mechanical_resolution["improvements"] == []
    end

    test "an ordinary turn banks the LP and spends nothing", %{session: session} do
      session = seed_lp(session, 3.0, "tracking")
      {_session, turn, _payload} = observe_sim(session, "look around", %{"tracking" => {100, 5}})

      session = reload(session.id)
      assert get_in(session.world_state, ["character", "skills", "tracking"]) == 15
      assert get_in(session.world_state, ["character", "learning_points", "tracking"]) == 3.0
      assert turn.mechanical_resolution["improvements"] == []
    end

    test "a short rest is not a long rest; six hours is", %{session: session} do
      session = seed_lp(session, 1.0, "tracking")
      {_s, short, _p} = wait_sim(session, "I rest for an hour", %{"tracking" => {100, 5}})
      assert short.mechanical_resolution["improvements"] == []

      {_s, long, _p} =
        wait_sim(reload(session.id), "I rest for six hours", %{"tracking" => {100, 5}})

      assert [%{"improved" => true}] = long.mechanical_resolution["improvements"]
    end

    test "the per-run growth log counts the attempts", %{session: session} do
      session = seed_lp(session, 2.0, "tracking")
      wait_sim(session, "I sleep", %{"tracking" => [15, {51, 5}]})

      growth = Growth.for_session(session.id)
      assert growth["attempts"] == 2
      assert growth["improvements"] == 1
      assert growth["skills"]["tracking"]["attempts"] == 2
    end

    test "from level 10 the LP wait for a rest spent reflecting on the skill", %{
      session: session
    } do
      session =
        put_character(session, fn character ->
          character
          |> Map.update("skills", %{"tracking" => 50}, &Map.put(&1, "tracking", 50))
          |> Map.put("learning_points", %{"tracking" => 4.0})
        end)

      {_s, plain, _p} = wait_sim(session, "I sleep", %{"tracking" => {100, 5}})
      assert plain.mechanical_resolution["improvements"] == []
      session = reload(session.id)
      assert get_in(session.world_state, ["character", "learning_points", "tracking"]) == 4.0

      # Reflecting the turn before counts, and the rest clears the list.
      {session, _t, _p} = observe_sim(session, "I think over my tracking of those prints", %{})
      assert get_in(session.world_state, ["character", "reflecting"]) == ["tracking"]

      {_s, rest, _p} = wait_sim(session, "I sleep", %{"tracking" => {100, 5}})
      assert [%{"improved" => true, "lp_spent" => 4}] = rest.mechanical_resolution["improvements"]

      session = reload(session.id)
      assert get_in(session.world_state, ["character", "skills", "tracking"]) == 55
      refute Map.has_key?(session.world_state["character"], "reflecting")
    end

    test "an attempt needs at least 11, even at level 0 or 1", %{session: session} do
      session =
        put_character(session, fn character ->
          character
          |> Map.update("skills", %{"tracking" => 0}, &Map.put(&1, "tracking", 0))
          |> Map.put("learning_points", %{"tracking" => 2.0})
        end)

      {_s, turn, _p} = wait_sim(session, "I sleep", %{"tracking" => [50, {51, 5}]})

      assert [%{"improved" => false}, %{"improved" => true}] =
               turn.mechanical_resolution["improvements"]

      assert get_in(reload(session.id).world_state, ["character", "skills", "tracking"]) == 5
    end

    test "the dead learn nothing", %{session: session} do
      session =
        session
        |> seed_lp(3.0, "tracking")
        |> put_character(&Map.put(&1, "vitality", "dead"))

      {_session, turn, _payload} = wait_sim(session, "I sleep", %{"tracking" => {100, 5}})

      session = reload(session.id)
      assert get_in(session.world_state, ["character", "skills", "tracking"]) == 15
      assert get_in(session.world_state, ["character", "learning_points", "tracking"]) == 3.0
      assert turn.mechanical_resolution["improvements"] == []
    end
  end

  describe "default variant: physical skills improve right away" do
    test "the turn of the failure resolves the LP, +1 and the LP are gone", %{session: session} do
      session = seed_lp(session, 3.0)
      {_s, turn, _p} = observe_sim(session, "look around", %{"climbing" => [20, {51, 5}]})

      session = reload(session.id)
      character = session.world_state["character"]
      assert get_in(character, ["skills", "climbing"]) == 20
      assert get_in(character, ["learning_points", "climbing"]) == 0.0
      assert character["improved_since_rest"] == ["climbing"]

      assert [%{"improved" => false, "lp_spent" => 1}, %{"improved" => true, "lp_cleared" => 1}] =
               turn.mechanical_resolution["improvements"]
    end

    test "at most +1 per long-rest cycle: later LP are dropped until the next rest", %{
      session: session
    } do
      session = seed_lp(session, 1.0)
      {session, _t, _p} = observe_sim(session, "look around", %{"climbing" => {100, 5}})
      assert get_in(session.world_state, ["character", "skills", "climbing"]) == 20

      session = seed_lp(session, 2.0, "climbing", 20)
      {session, capped, _p} = observe_sim(session, "look around", %{"climbing" => {100, 5}})
      assert capped.mechanical_resolution["improvements"] == []
      assert get_in(session.world_state, ["character", "skills", "climbing"]) == 20
      assert get_in(session.world_state, ["character", "learning_points", "climbing"]) == 0.0

      {session, _rest, _p} = wait_sim(session, "I sleep", %{})
      refute Map.has_key?(session.world_state["character"], "improved_since_rest")

      session = seed_lp(session, 2.0, "climbing", 20)
      {session, _t, _p} = observe_sim(session, "look around", %{"climbing" => {100, 5}})
      assert get_in(session.world_state, ["character", "skills", "climbing"]) == 25
    end

    test "too few LP for a roll wait within the cycle; the long rest clears them", %{
      session: session
    } do
      session = seed_lp(session, 1.0, "climbing", 35)
      {session, turn, _p} = observe_sim(session, "look around", %{"climbing" => {100, 5}})
      assert turn.mechanical_resolution["improvements"] == []
      assert get_in(session.world_state, ["character", "learning_points", "climbing"]) == 1.0

      {session, rest, _p} = wait_sim(session, "I sleep", %{"climbing" => {100, 5}})
      assert rest.mechanical_resolution["improvements"] == []
      assert get_in(session.world_state, ["character", "learning_points", "climbing"]) == 0.0
    end

    test "a failed roll spends its LP and keeps the remainder", %{session: session} do
      session = seed_lp(session, 4.0, "climbing", 35)
      {session, turn, _p} = observe_sim(session, "look around", %{"climbing" => 10})

      assert [%{"improved" => false, "lp_spent" => 3}] =
               turn.mechanical_resolution["improvements"]

      assert get_in(session.world_state, ["character", "learning_points", "climbing"]) == 1.0
    end

    test "from level 10 the reflection gate still applies", %{session: session} do
      session = seed_lp(session, 4.0, "climbing", 50)
      {session, plain, _p} = observe_sim(session, "look around", %{"climbing" => {100, 5}})
      assert plain.mechanical_resolution["improvements"] == []
      assert get_in(session.world_state, ["character", "learning_points", "climbing"]) == 4.0

      {session, _t, _p} =
        observe_sim(session, "I think over my climbing on that cliff", %{"climbing" => {100, 5}})

      assert get_in(session.world_state, ["character", "skills", "climbing"]) == 55
    end
  end

  test "wait does not emit player.improved", %{session: session} do
    session = seed_eligible(session)
    wait_sim(session, "I sleep", %{"climbing" => 20})

    kinds =
      SessionEvent
      |> where([e], e.game_session_id == ^session.id)
      |> select([e], e.kind)
      |> Repo.all()

    refute "player.improved" in kinds
  end

  test "mechanical_bounds stay silent about improvements", %{session: session} do
    session = seed_eligible(session)
    {_session, _turn, payload} = wait_sim(session, "I rest for an hour", %{"climbing" => 20})

    bounds =
      payload.mechanical_resolution
      |> MechanicalResolution.decode()
      |> Context.mechanical_bounds()

    refute bounds =~ "improv"
    refute bounds =~ "+1"
    refute bounds =~ "learned"
  end

  test "gm_system forbids skill patches and learned/XP/level narration" do
    gm = Files.gm_system()
    assert gm =~ "skills"
    assert gm =~ "learning_failures"
    assert gm =~ "you learned"
    assert gm =~ "XP"
    assert gm =~ "level"
  end

  defp seed_lp(session, lp, skill \\ "climbing", level \\ 15) do
    put_character(session, fn character ->
      character
      |> Map.update("skills", %{skill => level}, &Map.put(&1, skill, level))
      |> Map.put("learning_points", %{skill => lp})
    end)
  end

  defp put_character(session, fun) do
    world = Map.update!(session.world_state, "character", fun)

    session
    |> GameSession.changeset(%{world_state: world})
    |> Repo.update!()
  end

  defp observe_sim(session, raw, rolls) do
    player_action =
      PlayerAction.decode(%{
        "overall_intent" => raw,
        "action" => %{
          "action_type" => "observe",
          "target" => nil,
          "parameters" => %{"skill" => "climbing"}
        }
      })

    {:ok, payload} =
      Processor.simulate!(
        %Board{
          session: session,
          player_action: player_action,
          handler: ActionHandler.resolve(player_action),
          mechanical: %MechanicalResolution{outcome: "none"},
          opts: [improvement_rolls: rolls]
        },
        raw
      )

    {reload(session.id), latest_turn(session.id), payload}
  end

  defp seed_eligible(session) do
    character = session.world_state["character"]

    character =
      character
      |> Map.update("skills", %{"climbing" => 15}, &Map.put(&1, "climbing", 15))
      |> Map.put("learning_points", %{"climbing" => 5.0})
      |> Map.put("learning_failures", %{"climbing" => 3})

    world = put_in(session.world_state, ["character"], character)

    session
    |> GameSession.changeset(%{world_state: world})
    |> Repo.update!()
  end

  defp wait_sim(session, raw, rolls) do
    player_action = wait_action(raw)
    handler = ActionHandler.resolve(player_action)

    {:ok, payload} =
      Processor.simulate!(
        %Board{
          session: session,
          player_action: player_action,
          handler: handler,
          mechanical: %MechanicalResolution{outcome: "none"},
          opts: [improvement_rolls: rolls]
        },
        raw
      )

    {reload(session.id), latest_turn(session.id), payload}
  end

  defp wait_action(raw) do
    {bundle, _} = Intent.resolve_bundle(raw, %{"exits" => [], "present_npcs" => []})
    Intent.validate_player_action(bundle, %{})
  end

  defp latest_turn(session_id) do
    Turn
    |> where([t], t.game_session_id == ^session_id)
    |> order_by([t], desc: t.turn_number)
    |> limit(1)
    |> Repo.one!()
  end

  defp reload(id), do: Sessions.get_session!(id)
end
