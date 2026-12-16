defmodule TalesForge.Game.Rules.CombatTurnTest do
  @moduledoc "The opposed combat steps in the turn pipe."
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Notice
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State

  @flags %{
    turn_outcome_in_prompt: true,
    skill_detail_level: false
  }

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Fight", adventure_id: "tin_valley"})
    %{session: session}
  end

  defp turn(session, text, opts \\ []) do
    action = %PlayerAction{
      overall_intent: text,
      action: %SingleAction{
        action_type: :combat,
        target: Keyword.get(opts, :target),
        parameters: Map.merge(%{"skill" => "melee_combat"}, Keyword.get(opts, :params, %{}))
      }
    }

    flags = Map.merge(@flags, Keyword.get(opts, :flags, %{}))

    {session, 1}
    |> State.new({text, action}, Keyword.merge(opts, flags: flags, role: :playtest))
    |> Rolls.apply()
  end

  test "an unclear target rolls nothing and the turn asks the player", %{session: session} do
    t = turn(session, "I lash out wildly")

    assert t.outcome.handler.state_hints["combat_target_unclear"]
    assert t.outcome.handler.state_hints["rejected"]
    assert t.outcome.mechanical.roll == nil
    assert %{"target_unclear" => _names} = t.outcome.combat

    prompt = t |> Notice.select() |> Prompt.build()
    text = prompt.prompt.messages |> Enum.map_join("\n", & &1.content)
    assert text =~ "Ask the player whom the character attacks"
  end

  test "an attack on a person outside the world data makes a minor foe", %{session: session} do
    t = turn(session, "I attack the miner", combat_rolls: %{attack: 1})

    assert %{"defender" => "a miner", "minor" => true, "defender_vitality" => "down"} =
             t.outcome.combat

    world = t.outcome.board.world
    refute Map.has_key?(world, "npc_state")

    assert %TalesForge.Characters.GameCharacter{minor: true, lifetime: :scene, vitality: "down"} =
             t.outcome.board.cast["foe_miner"]

    assert t.outcome.board.cast["foe_miner"].location_id == world["location_id"]
    assert Enum.any?(t.outcome.board.events, &(&1["kind"] == "npc.down"))
    assert t.outcome.board.outcome["combat"]["defender_id"] == "foe_miner"
    assert world["character"]["wounds"] in [0, nil]

    prompt = t |> Notice.select() |> Prompt.build()
    text = prompt.prompt.messages |> Enum.map_join("\n", & &1.content)
    assert text =~ "## Combat exchange (rolled by the server)"
    assert text =~ "The target is a miner."
  end

  test "a miss with no counterattack gives the player no wound", %{session: session} do
    t = turn(session, "I attack the miner", combat_rolls: %{attack: 19, counter_chance: 0.99})

    refute t.outcome.combat["attack"]["hit"]
    assert t.outcome.combat["counter"] == nil
    assert t.outcome.board.world["character"]["wounds"] in [0, nil]
  end

  describe "d20 attack results" do
    test "a natural 20 is a fumble, and the outcome keeps it", %{session: session} do
      t =
        turn(session, "I attack the miner",
          combat_rolls: %{attack: 20, counter_chance: 0.99, death: 1}
        )

      assert t.outcome.combat["attack"]["result"] == "fumble"
      assert t.outcome.mechanical.outcome == "fumble"
      assert t.outcome.combat["self_wound"]
    end

    test "a miss is a failure with no partial success", %{session: session} do
      t = turn(session, "I attack the miner", combat_rolls: %{attack: 2, counter_chance: 0.99})
      target = t.outcome.combat["attack"]["target"]
      miss = if target + 1 == 20, do: 19, else: target + 1

      t =
        turn(session, "I attack the miner", combat_rolls: %{attack: miss, counter_chance: 0.99})

      assert t.outcome.mechanical.outcome == "failure"
      refute t.outcome.combat["attack"]["hit"]
      assert t.outcome.combat["attack"]["result"] == "failure"
    end

    test "a natural 1 hits", %{session: session} do
      t = turn(session, "I attack the miner", combat_rolls: %{attack: 1, counter_chance: 0.99})
      assert t.outcome.combat["attack"]["hit"]
      assert t.outcome.mechanical.outcome == "success"
    end
  end

  test "a person picked from the whom question is the target", %{session: session} do
    world = session.world_state
    [npc_id | _] = world["present_npcs"]

    t =
      turn(session, "I attack",
        target: npc_id,
        params: %{"target_chosen" => true},
        combat_rolls: %{attack: 1, counter_chance: 0.99}
      )

    refute t.outcome.handler.state_hints["combat_target_unclear"]
    assert t.outcome.combat["defender_id"] == npc_id
  end
end
