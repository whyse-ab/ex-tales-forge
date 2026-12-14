defmodule TalesForge.Game.Rules.TrainTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.ActionHandler
  alias TalesForge.Game.Board
  alias TalesForge.Game.Context
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Processor
  alias TalesForge.Game.Rules.Train
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Structs.MechanicalResolution
  alias TalesForge.Game.Structs.PlayerAction
  alias TalesForge.Game.Structs.SingleAction
  alias TalesForge.Game.Trade.Inventory
  alias TalesForge.Repo
  alias TalesForge.World.Clock

  @inn_context %{
    "exits" => ["market_square"],
    "exit_names" => %{"market_square" => "Market Square"},
    "present_npcs" => ["innkeep"],
    "npc_details" => %{"innkeep" => %{"name" => "Brenna Holt", "role" => "innkeep"}}
  }

  setup do
    {:ok, session} =
      Sessions.create_session(%{name: "Trainers", adventure_id: "tin_valley"})

    %{session: session}
  end

  test "heuristic trains persuasion with Brenna for a day" do
    {bundle, _} = Intent.resolve_bundle("I train persuasion with Brenna for a day", @inn_context)
    action = hd(bundle.actions)

    assert action.action_type == :train
    assert action.target == "innkeep"
    assert action.parameters["skill"] == "persuasion"
    assert action.parameters["ticks"] == 96
  end

  test "spend three days training is train not wait" do
    {bundle, _} =
      Intent.resolve_bundle(
        "I spend three days training persuasion with Brenna",
        @inn_context
      )

    action = hd(bundle.actions)
    assert action.action_type == :train
    refute action.action_type == :wait
    assert action.parameters["ticks"] == 288
  end

  test "practice without a person stays wait" do
    {bundle, _} = Intent.resolve_bundle("I practice stealth for a day", @inn_context)
    assert hd(bundle.actions).action_type == :wait
  end

  test "happy path spends a day, one free attempt at +25, deducts the day fee", %{
    session: session
  } do
    session = seed_persuasion(session)
    before_coins = Inventory.coin_total_copper(session.world_state["character"]["coins"])
    before_tick = session.world_state["world_tick"]

    {_session, turn, payload} =
      train_sim(session, "I train persuasion with Brenna for a day", %{"persuasion" => {26, 5}})

    session = reload(session.id)
    character = session.world_state["character"]

    assert get_in(character, ["skills", "persuasion"]) == 20
    assert Map.get(character["learning_points"], "persuasion") == 0
    assert Map.get(character["learning_failures"], "persuasion") == 0
    assert Inventory.coin_total_copper(character["coins"]) == before_coins - 50
    assert session.world_state["world_tick"] == before_tick + 96
    assert payload.mechanical_resolution["training"] == "took_place"

    assert [
             %{
               "skill" => "persuasion",
               "roll" => 26,
               "raw_skill" => 15,
               "improved" => true,
               "bonus" => 25,
               "lp_spent" => 0,
               "trainer_npc_id" => "innkeep"
             }
           ] = turn.mechanical_resolution["improvements"]
  end

  test "three-day train still attempts one improvement", %{session: session} do
    session = seed_persuasion(session)
    before_coins = Inventory.coin_total_copper(session.world_state["character"]["coins"])

    {_session, turn, _payload} =
      train_sim(
        session,
        "I spend three days training persuasion with Brenna",
        %{"persuasion" => 5}
      )

    session = reload(session.id)
    assert length(turn.mechanical_resolution["improvements"]) == 1

    assert Inventory.coin_total_copper(session.world_state["character"]["coins"]) ==
             before_coins - 150
  end

  test "declined when trainer is not present", %{session: session} do
    session = seed_persuasion(session)
    before = snapshot(session)

    {_session, turn, payload} =
      train_sim(session, absent_osric_action(), %{"persuasion" => {100, 5}})

    session = reload(session.id)
    assert_unchanged(session, before)
    assert payload.mechanical_resolution["training"] == "declined"
    assert turn.mechanical_resolution["improvements"] == []
    assert session.world_state["world_tick"] == before.tick + 1
  end

  test "declined when the player cannot pay", %{session: session} do
    session =
      session
      |> seed_persuasion()
      |> put_character(&Map.put(&1, "coins", %{"gold" => 0, "silver" => 0, "copper" => 0}))

    before = snapshot(session)

    {_session, turn, payload} =
      train_sim(session, "I train persuasion with Brenna for a day", %{"persuasion" => {100, 5}})

    session = reload(session.id)
    assert_unchanged(session, before)
    assert payload.mechanical_resolution["training"] == "declined"
    assert turn.mechanical_resolution["improvements"] == []
  end

  test "declined when vitality is down", %{session: session} do
    session =
      session
      |> seed_persuasion()
      |> put_character(&Map.put(&1, "vitality", "down"))

    before = snapshot(session)

    {_session, turn, payload} =
      train_sim(session, "I train persuasion with Brenna for a day", %{"persuasion" => {100, 5}})

    session = reload(session.id)
    assert_unchanged(session, before)
    assert payload.mechanical_resolution["training"] == "declined"
    assert turn.mechanical_resolution["improvements"] == []
  end

  test "declined when vitality is dead", %{session: session} do
    session =
      session
      |> seed_persuasion()
      |> put_character(&Map.put(&1, "vitality", "dead"))

    before = snapshot(session)

    {_session, turn, payload} =
      train_sim(session, "I train persuasion with Brenna for a day", %{"persuasion" => {100, 5}})

    session = reload(session.id)
    assert_unchanged(session, before)
    assert payload.mechanical_resolution["training"] == "declined"
    assert turn.mechanical_resolution["improvements"] == []
  end

  test "no LP and no failure needed", %{session: session} do
    session = seed_bars(session, %{}, %{})

    {_session, turn, payload} =
      train_sim(session, "I train persuasion with Brenna for a day", %{"persuasion" => {100, 5}})

    assert payload.mechanical_resolution["training"] == "took_place"
    assert [%{"improved" => true, "lp_spent" => 0}] = turn.mechanical_resolution["improvements"]
    assert get_in(reload(session.id).world_state, ["character", "skills", "persuasion"]) == 20
  end

  test "declined when Brenna has no authored stealth", %{session: session} do
    session =
      seed_bars(session, %{"stealth" => 0.5}, %{"stealth" => 3})

    before = snapshot(session)

    {_session, turn, payload} =
      train_sim(session, "I train stealth with Brenna for a day", %{"stealth" => {100, 5}})

    session = reload(session.id)
    assert_unchanged(session, before)
    assert payload.mechanical_resolution["training"] == "declined"
    assert turn.mechanical_resolution["improvements"] == []
  end

  test "mechanical_bounds name training without +1", %{session: session} do
    session = seed_persuasion(session)
    {_session, _turn, payload} = train_sim(session, "I train persuasion with Brenna for a day")

    bounds =
      payload.mechanical_resolution
      |> MechanicalResolution.decode()
      |> Context.mechanical_bounds()

    assert bounds =~ "training: took_place"
    refute bounds =~ "+1"
    refute bounds =~ "improv"
    refute bounds =~ "learned"
  end

  test "declined bounds name training declined", %{session: session} do
    session = seed_persuasion(session)

    {_session, _turn, payload} = train_sim(session, absent_osric_action())

    bounds =
      payload.mechanical_resolution
      |> MechanicalResolution.decode()
      |> Context.mechanical_bounds()

    assert bounds =~ "training: declined"
    refute bounds =~ "+1"
  end

  test "train does not emit player.improved", %{session: session} do
    session = seed_persuasion(session)
    train_sim(session, "I train persuasion with Brenna for a day", %{"persuasion" => 5})

    kinds =
      SessionEvent
      |> where([e], e.game_session_id == ^session.id)
      |> select([e], e.kind)
      |> Repo.all()

    refute "player.improved" in kinds
  end

  test "train handler tick_delta matches wait" do
    player_action = train_action("I train persuasion with Brenna for a day")
    handler = ActionHandler.resolve(player_action)
    assert handler.handler == "train"
    assert ActionHandler.tick_delta(handler) == 96
  end

  test "session fee is per day with a one-day minimum" do
    assert Train.session_fee(50, 4) == 50
    assert Train.session_fee(50, 96) == 50
    assert Train.session_fee(50, 288) == 150
    assert Train.session_fee(80, Clock.ticks_per_day() * 2) == 160
  end

  # 0.0 LP leave nothing to spend at the end of the turn.
  defp seed_persuasion(session) do
    seed_bars(session, %{"persuasion" => 0.0}, %{"persuasion" => 0})
  end

  defp seed_bars(session, lp, failures) do
    put_character(session, fn character ->
      character
      |> Map.update("learning_points", lp, &Map.merge(&1, lp))
      |> Map.update("learning_failures", failures, &Map.merge(&1, failures))
    end)
  end

  defp put_character(session, fun) do
    character = fun.(session.world_state["character"])
    world = put_in(session.world_state, ["character"], character)

    session
    |> GameSession.changeset(%{world_state: world})
    |> Repo.update!()
  end

  defp train_sim(session, raw_or_action, rolls \\ %{})

  defp train_sim(session, raw, rolls) when is_binary(raw) do
    train_sim(session, train_action(raw), rolls)
  end

  defp train_sim(session, %PlayerAction{} = player_action, rolls) do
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
        player_action.overall_intent
      )

    {reload(session.id), latest_turn(session.id), payload}
  end

  defp train_action(raw) do
    {bundle, _} = Intent.resolve_bundle(raw, @inn_context)
    Intent.validate_player_action(bundle, @inn_context)
  end

  defp absent_osric_action do
    %PlayerAction{
      overall_intent: "I train persuasion with Osric for a day",
      action: %SingleAction{
        action_type: :train,
        target: "guild_steward",
        parameters: %{"skill" => "persuasion", "ticks" => 96}
      }
    }
  end

  defp snapshot(session) do
    character = session.world_state["character"]

    %{
      skills: character["skills"],
      lp: character["learning_points"],
      failures: character["learning_failures"],
      coins: character["coins"],
      tick: session.world_state["world_tick"]
    }
  end

  defp assert_unchanged(session, before) do
    character = session.world_state["character"]
    assert character["skills"] == before.skills
    assert character["learning_points"] == before.lp
    assert character["learning_failures"] == before.failures
    assert character["coins"] == before.coins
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
