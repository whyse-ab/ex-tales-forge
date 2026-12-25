defmodule TalesForge.Game.Rules.ActionsTurnTest do
  @moduledoc """
  Playtest-safe turns through the public turn path (`State.new/3` then
  `PremiseCheck.Step.check/1` and `Game.Rolls.apply/1`) for the action handler.
  No LLM calls.
  """
  use TalesForge.DataCase, async: true

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Actions.IntentExtraction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Context
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Table", adventure_id: "tin_valley"})
    %{session: session}
  end

  defp play(session, {text, type, target, params}) do
    extraction = %IntentExtraction{
      overall_intent: text,
      actions: [%SingleAction{action_type: type, target: target, parameters: params}]
    }

    action = Intent.validate_player_action(extraction, Context.build_intent_context(session))

    {session, 1}
    |> State.new({text, action}, role: :playtest)
    |> PremiseCheck.Step.check()
    |> Rolls.apply()
  end

  test "a move to an exit plays as words; `/go` to the exit moves", %{session: session} do
    turn =
      play(
        session,
        {"I head out to the market square", :move, Ids.place_id_called("the square"), %{}}
      )

    assert turn.outcome.handler.handler == "narrate"
    assert Sessions.get_session!(session.id).world_state["location_id"] == Ids.start_place_id()

    me = TalesForge.Game.Chronicle.Cast.player(session.id)

    assert %{outcome: {:ok, _}} =
             TalesForge.Game.slash_command(session.id, me, "/go market square")

    assert Sessions.get_session!(session.id).world_state["location_id"] ==
             Ids.place_id_called("the square")
  end

  test "a wait takes the wait handler with its ticks", %{session: session} do
    turn = play(session, {"I wait a while", :wait, nil, %{"ticks" => 3}})
    handler = turn.outcome.handler
    assert {handler.handler, handler.notes} == {"wait", "Wait 3 ticks."}
    assert handler.state_hints == %{"ticks" => 3}
  end

  test "a buy takes the inventory handler", %{session: session} do
    turn = play(session, {"I buy an ale from the innkeeper", :buy, nil, %{"item_id" => "ale"}})
    handler = turn.outcome.handler
    assert {handler.handler, handler.notes} == {"inventory", "Inventory buy."}
    assert handler.state_hints["action_type"] == "buy"
    assert handler.state_hints["parameters"] == %{"item_id" => "ale"}
  end
end
