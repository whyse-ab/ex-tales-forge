defmodule TalesForge.Game.GorimClarifyReplayTest do
  @moduledoc """
  Card A, PR A1: an unclear turn (`TalesForge.Game.Clarify`) moves nothing,
  and the GM prompt carries only the question. Replays the clarify turns 1, 3
  and 4 of Fredrik's prod game as Gorim Stonehand
  (`test/fixtures/turn_replay/gorim_c716026a.json`), with the GM stubbed to
  the narration it gave on prod. On turn 3 that narration took the coins and
  served the food, so the prose check flags it, with no state flag on.
  """
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.TurnProcessor
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.{GameSession, SessionEvent}

  @fixture Path.expand("../../fixtures/turn_replay/gorim_c716026a.json", __DIR__)
  @env ~w(TURN_STATE_FROM_MECHANICS TURN_APPLY_OUTCOMES)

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

  test "turns 1, 3 and 4: nothing moves, the prompt has no action to answer, turn 3's prose is flagged" do
    fixture = @fixture |> File.read!() |> Jason.decode!()

    for step <- fixture["turns"] do
      label = "Gorim turn #{step["turn"]}: #{step["text"]}"
      stub_gm(step["recorded_narrative"])
      session = session(fixture, step["world"])
      before = books(session.id)

      assert {:ok, _} = TurnProcessor.run(session.id, {step["text"], step["player_action"]}),
             label

      assert_received {:gm_prompt, prompt}

      assert books(session.id) == before, label
      assert prompt =~ "## Player's intent: unclear, nothing happened", label

      assert prompt =~
               "Unclear player action (turn 1): nothing happened; voice only the question above.",
             label

      refute prompt =~ "to answer now in the story", label
      refute prompt =~ "Validated player action", label
      refute prompt =~ "Action handler result", label
      refute prompt =~ ~s("action_type"), label

      assert mismatch_kinds(session.id) == step["expect"]["prose_mismatch_kinds"], label
    end
  end

  # Case's invariant: a clarify turn moves no clock, like a refused move. The
  # turn's rules mark it no-action (`ActionHandler.put_clarify_no_action/2`), so
  # `ActionHandler.tick_delta/1` is 0.
  test "a clarify turn costs no game time" do
    fixture = @fixture |> File.read!() |> Jason.decode!()

    for step <- fixture["turns"] do
      stub_gm(step["recorded_narrative"])
      session = session(fixture, step["world"])
      tick = GameSessions.get_session!(session.id).world_state["world_tick"]

      assert {:ok, _} = TurnProcessor.run(session.id, {step["text"], step["player_action"]})

      assert GameSessions.get_session!(session.id).world_state["world_tick"] == tick,
             "Gorim turn #{step["turn"]}: the clarify turn moved the clock"
    end
  end

  # Case: the NPC really did speak, so the "talked to" signal stays on a
  # clarify turn. Gorim turn 1 addresses Brenna Holt (`innkeep`).
  test "Gorim turn 1: the clarify turn keeps the NPC talked-to signal" do
    fixture = @fixture |> File.read!() |> Jason.decode!()
    step = Enum.find(fixture["turns"], &(&1["turn"] == 1))
    stub_gm(step["recorded_narrative"])
    session = session(fixture, step["world"])
    before = relationship(session.id, "innkeep")

    assert {:ok, _} = TurnProcessor.run(session.id, {step["text"], step["player_action"]})

    assert_in_delta relationship(session.id, "innkeep"), before + 0.05, 1.0e-9

    refute Enum.any?(memories(session.id, "innkeep"), &(&1["summary"] =~ step["text"])),
           "the innkeep keeps a copy of the player's words"
  end

  # The same words as a plain `speak`, without the clarify marker, keep
  # their 1 tick.
  test "a plain speak turn without clarify still costs 1 tick" do
    fixture = @fixture |> File.read!() |> Jason.decode!()
    step = Enum.find(fixture["turns"], &(&1["turn"] == 1))
    plain = Map.delete(step["player_action"], "clarify")
    stub_gm(step["recorded_narrative"])
    session = session(fixture, step["world"])
    tick = GameSessions.get_session!(session.id).world_state["world_tick"]

    assert {:ok, _} = TurnProcessor.run(session.id, {step["text"], plain})

    assert GameSessions.get_session!(session.id).world_state["world_tick"] == tick + 1
  end

  # Front clocks (Case's card after #802): a zero-tick turn moves no front
  # clock either. New Tin Valley sessions have the tinjacks front (the
  # antagonist extension) and the miners' guild front.
  test "Gorim turn 1: a clarify turn leaves the tinjacks and guild clocks unchanged" do
    fixture = @fixture |> File.read!() |> Jason.decode!()
    step = Enum.find(fixture["turns"], &(&1["turn"] == 1))
    stub_gm(step["recorded_narrative"])
    session = session(fixture, step["world"])
    before = front_clocks(session.id)
    assert %{trouble: 0, clear_orcs: 0} = before

    assert {:ok, _} = TurnProcessor.run(session.id, {step["text"], step["player_action"]})

    assert front_clocks(session.id) == before
  end

  test "a refused move leaves the tinjacks and guild clocks unchanged" do
    fixture = @fixture |> File.read!() |> Jason.decode!()
    session = session(fixture, %{})
    before = front_clocks(session.id)
    tick = GameSessions.get_session!(session.id).world_state["world_tick"]
    text = "I walk to the dragon"

    refused = %{
      "overall_intent" => text,
      "action" => %{
        "action_type" => "move",
        "target" => "dragon",
        "parameters" => %{"no_move" => true, "no_place" => "dragon"}
      },
      "deferred_actions" => [],
      "confidence" => 0.9
    }

    assert {:ok, _} = TurnProcessor.run(session.id, {text, refused})

    assert GameSessions.get_session!(session.id).world_state["world_tick"] == tick
    assert front_clocks(session.id) == before
  end

  test "Gorim turn 2, a buy, advances the tinjacks and guild clocks by 1" do
    fixture = @fixture |> File.read!() |> Jason.decode!()
    session = session(fixture, %{})

    text =
      "how about both the stew and the bread? I smile - my stomach says there is room for both"

    buy = %{
      "overall_intent" => text,
      "action" => %{"action_type" => "buy", "target" => "innkeep", "parameters" => %{}},
      "deferred_actions" => [],
      "confidence" => 0.9
    }

    assert {:ok, _} = TurnProcessor.run(session.id, {text, buy})

    assert front_clocks(session.id) == %{trouble: 1, clear_orcs: 1}
  end

  test "a wait advances the tinjacks and guild clocks by the ticks waited" do
    fixture = @fixture |> File.read!() |> Jason.decode!()
    session = session(fixture, %{})
    text = "I wait for an hour"

    wait = %{
      "overall_intent" => text,
      "action" => %{"action_type" => "wait", "target" => nil, "parameters" => %{"ticks" => 4}},
      "deferred_actions" => [],
      "confidence" => 0.9
    }

    assert {:ok, _} = TurnProcessor.run(session.id, {text, wait})

    assert front_clocks(session.id) == %{trouble: 4, clear_orcs: 4}
  end

  defp front_clocks(session_id) do
    clock = fn front_id, name ->
      session_id
      |> TalesForge.Fronts.get_instance(front_id)
      |> get_in([Access.key(:runtime_state), "clocks", name, "value"])
    end

    %{trouble: clock.("tinjacks", "trouble"), clear_orcs: clock.("miners_guild", "clear_orcs")}
  end

  defp memories(session_id, npc_id),
    do:
      session_id
      |> TalesForge.GameCharacter.Rows.get(npc_id)
      |> Map.fetch!(:runtime_state)
      |> Map.get("memories", [])

  defp relationship(session_id, npc_id),
    do:
      TalesForge.GameCharacter.Relationships.score(
        TalesForge.GameCharacter.Store.get_by_slug(session_id, npc_id).id,
        TalesForge.GameCharacter.Relationships.player_id(session_id)
      )

  defp stub_gm(narrative) do
    test_pid = self()

    stub_llm(fn
      :gm, user, _system ->
        send(test_pid, {:gm_prompt, user})
        %{"narrative" => narrative}

      _kind, _user, _system ->
        :default
    end)
  end

  defp session(fixture, extra_world) do
    {:ok, session} =
      GameSessions.create_session(%{name: "Gorim replay", adventure_id: fixture["adventure_id"]})

    session = GameSessions.get_session!(session.id)
    start = fixture["start"]

    character =
      session.world_state["character"]
      |> Map.merge(%{
        "coins" => start["coins"],
        "inventory" => start["inventory"],
        "location_id" => fixture["location_id"]
      })

    world =
      session.world_state
      |> Map.merge(extra_world)
      |> Map.merge(%{"character" => character, "location_id" => fixture["location_id"]})

    session |> GameSession.changeset(%{world_state: world}) |> save_session!()
  end

  # The character's coins and pack, and every trader's purse and stock.
  defp books(session_id) do
    session = GameSessions.get_session!(session_id)
    character = session.world_state["character"]

    traders =
      Repo.all(
        from(c in TalesForge.Schemas.GameCharacter,
          where: c.game_session_id == ^session_id,
          select: {c.slug, c.coins, c.inventory},
          order_by: c.slug
        )
      )

    {character["coins"], character["inventory"], traders}
  end

  defp mismatch_kinds(session_id) do
    SessionEvent
    |> where([e], e.game_session_id == ^session_id and e.kind == "turn.prose_mismatch")
    |> select([e], e.payload)
    |> Repo.all()
    |> Enum.flat_map(& &1["mismatches"])
    |> Enum.map(& &1["kind"])
    |> Enum.uniq()
  end
end
