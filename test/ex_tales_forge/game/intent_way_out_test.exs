defmodule TalesForge.Game.IntentWayOutTest do
  @moduledoc """
  Issue #1061: plain-English way-out phrases ("step outside", "go outside",
  "leave", "leave the inn", "leave the village") resolve to the parent place
  via Movement.way_out/2 and drop clarification on both Jev and heuristic paths.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.Jev.Intent, as: JevIntent
  alias TalesForge.AI.Jev.Intent.Read
  alias TalesForge.Game.Actions.IntentExtraction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Talk.Read, as: TalkRead
  alias TalesForge.Game.Context
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Sessions

  @phrases ["step outside", "go outside", "leave", "leave the inn"]

  setup do
    {:ok, session} = Sessions.create_session(%{name: "WayOut", adventure_id: "tin_valley"})
    context = Context.build_intent_context(session)
    %{session: session, context: context, me: Cast.player(session.id)}
  end

  describe "stubbed Jev reply (move, no destination, clarify)" do
    test "Jev.Intent.decide/1 resolves all way-out phrases in Valley Inn to tin_valley_village with no clarify",
         %{context: context} do
      candidates = Read.candidates(context)

      for phrase <- @phrases do
        reply = %{
          action: :move,
          target: :none,
          skill: :none,
          later: :none,
          safety: :benign,
          confidence: %{action: 0.40, target: 0.30, safety: 0.97},
          probabilities: %{action: %{move: 0.60, other: 0.40}}
        }

        reading = Read.decode(reply, candidates, text: phrase, context: context)

        assert {:act, player_action, _gm, _meta} =
                 JevIntent.decide(%Read{
                   reading: reading,
                   candidates: candidates,
                   context: context,
                   raw_action: phrase,
                   latency_ms: 1
                 }),
               "expected :act for #{inspect(phrase)}"

        assert player_action.action.target == "tin_valley_village", phrase
        assert player_action.clarify == nil, phrase
      end
    end

    test "Chronicle.Talk.Read.command/3 resolves Jev %{verb: \"/go\"} with no place slot for all way-out phrases",
         %{session: session, me: me} do
      rows = Chronicle.load(session.id)

      for phrase <- @phrases do
        assert {:ok, cmd} = TalkRead.command({rows, me}, phrase, %{verb: "/go"}), phrase
        assert cmd.verb == :go
        assert cmd.where == "tin_valley_village"
      end
    end

    test "Intent.resolve_way_out/2 fills destination and drops needs_clarification on a move extraction",
         %{context: context} do
      for phrase <- @phrases do
        extraction = %IntentExtraction{
          overall_intent: phrase,
          actions: [%SingleAction{action_type: :move, target: nil, parameters: %{}}],
          primary_index: 0,
          confidence: 0.40,
          needs_clarification: true
        }

        resolved = Intent.resolve_way_out(extraction, context)

        assert [%SingleAction{action_type: :move, target: "tin_valley_village"}] =
                 resolved.actions

        assert resolved.needs_clarification == false
      end
    end
  end

  describe "heuristic path" do
    test "resolves way-out phrases inside Valley Inn to tin_valley_village with no clarify", %{
      context: context
    } do
      for phrase <- @phrases do
        extraction = Intent.heuristic_intent(phrase, context)

        assert [%SingleAction{action_type: :move, target: "tin_valley_village"}] =
                 extraction.actions,
               phrase

        assert extraction.needs_clarification == false, phrase

        player_action = Intent.extract_intent(phrase, context)
        assert player_action.action.target == "tin_valley_village", phrase
        assert player_action.clarify == nil, phrase
      end
    end

    test "does not treat 'leave a copper' as leaving the inn", %{context: context} do
      refute Intent.way_out_text?("leave a copper for luck")
      assert Intent.way_out_destination("leave a copper for luck", context) == nil
    end
  end
end
