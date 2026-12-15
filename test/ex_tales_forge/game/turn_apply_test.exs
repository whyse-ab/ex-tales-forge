defmodule TalesForge.Game.TurnApplyTest do
  @moduledoc """
  Sleep, pay and move turns: the room payment and the moves.
  The cases come from Gentry's v179 playtest session 75bc6057.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Context
  alias TalesForge.Game.Intent

  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.IntentExtraction
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction

  alias TalesForge.Game.Effects
  alias TalesForge.Game.Gm
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Notice
  alias TalesForge.Game.Outcome
  alias TalesForge.Game.Place
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Reactions
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State

  defp play(session, text, action) do
    me = self()

    adapters = %Effects{
      npc: fn _moment -> [] end,
      gm: fn %TalesForge.AI.LLM.GmTurn{messages: messages} ->
        send(me, {:gm_prompt, messages |> Enum.map_join("\n", &to_string(&1.content))})

        {:ok, %GMReply{narrative: "The night passes."}}
      end,
      stream: fn _id, _chunk -> :ok end,
      store: fn %Persist{world: world, ctx: ctx} = store ->
        send(me, {:stored, world, ctx.handler})
        Persist.persist(store)
      end
    }

    player_action = %PlayerAction{overall_intent: text, action: intent(session, text, action)}

    {session, 1}
    |> State.new({text, player_action}, adapters: adapters, flags: %{}, role: :playtest)
    |> PremiseCheck.Step.check()
    |> Rolls.apply()
    |> Reactions.react()
    |> Place.settle()
    |> Notice.select()
    |> Prompt.build()
    |> Gm.narrate()
    |> Outcome.persist()

    assert_received {:stored, world, handler}
    {world, handler}
  end

  # A move is validated by the intent step, as Jev's reading is
  # (`TalesForge.Game.Intent`): the words settle where it goes.
  defp intent(session, text, %SingleAction{action_type: :move} = move) do
    extraction = %IntentExtraction{overall_intent: text, actions: [move]}
    Intent.validate_player_action(extraction, Context.build_intent_context(session)).action
  end

  defp intent(_session, _text, action), do: action

  defp session(adventure, location, present) do
    {:ok, session} = Sessions.create_session(%{name: "Apply", adventure_id: adventure})

    world =
      session.world_state
      |> Map.put("location_id", location)
      |> put_in(["character", "location_id"], location)
      |> Map.put("present_npcs", present)

    %{session | world_state: world}
  end

  @spend %SingleAction{action_type: :spend, target: nil, parameters: %{"amount_copper" => 0}}
  @pay_sleep "I pay for a room and go to sleep"

  describe "pay for a room and go to sleep" do
    # The payment is refused and nothing else is done, so the turn costs no
    # time (playtest v392; it cost one tick before).
    test "no coins move, and the refused turn costs no time" do
      s = session("crossroads_ledger", "weary_pilgrim", ["marta_kellen"])
      tick = s.world_state["world_tick"]

      {world, _handler} = play(s, @pay_sleep, @spend)

      assert world["character"]["coins"] == s.world_state["character"]["coins"]
      assert world["world_tick"] == tick
    end
  end

  test "sleep in the field: no bed, and the clock moves 1 hour" do
    s = session("crossroads_ledger", "crossroads_square", [])
    tick = s.world_state["world_tick"]
    rest = %SingleAction{action_type: :rest, target: nil, parameters: %{}}

    {world, handler} = play(s, "I lie down in the field and go to sleep", rest)

    assert handler.notes =~ "no bed"
    assert world["world_tick"] == tick + 4
  end

  describe "move" do
    test "to an unknown place: /go is refused, and nothing moves" do
      s = session("crossroads_ledger", "crossroads_square", [])
      me = TalesForge.Game.Chronicle.Cast.player(s.id)

      assert %{outcome: {:ok, _}} =
               TalesForge.Game.slash_command(s.id, me, "/go crossroads square")

      before = Sessions.get_session!(s.id).world_state
      said = TalesForge.Game.slash_command(s.id, me, "/go fields")

      assert {:refused, reason} = said.outcome
      assert reason =~ "there's no fields you know of"
      world = Sessions.get_session!(s.id).world_state
      assert world["location_id"] == "crossroads_square"
      assert world["world_tick"] == before["world_tick"]
    end

    test "to a known place: /go changes the location" do
      s = session("crossroads_ledger", "crossroads_square", [])
      me = TalesForge.Game.Chronicle.Cast.player(s.id)

      assert %{outcome: {:ok, _}} =
               TalesForge.Game.slash_command(s.id, me, "/go crossroads square")

      assert %{outcome: {:ok, _}} = TalesForge.Game.slash_command(s.id, me, "/go weary pilgrim")

      assert Sessions.get_session!(s.id).world_state["location_id"] == "weary_pilgrim"
    end
  end

  describe "Gentry's live session f3a7bac0 (2026-10-13), Jev readings as recorded" do
    test "turn 3: /go old mill is rejected" do
      s = session("crossroads_ledger", "crossroads_square", ["worried_merchant"])
      me = TalesForge.Game.Chronicle.Cast.player(s.id)

      assert %{outcome: {:ok, _}} =
               TalesForge.Game.slash_command(s.id, me, "/go crossroads square")

      said = TalesForge.Game.slash_command(s.id, me, "/go old mill")

      assert {:refused, reason} = said.outcome
      assert reason =~ "there's no old mill you know of"
      assert Sessions.get_session!(s.id).world_state["location_id"] == "crossroads_square"
    end

    test "turn 4: /go weary pilgrim from the square goes to the Weary Pilgrim" do
      s = session("crossroads_ledger", "crossroads_square", ["worried_merchant"])
      me = TalesForge.Game.Chronicle.Cast.player(s.id)

      assert %{outcome: {:ok, _}} =
               TalesForge.Game.slash_command(s.id, me, "/go crossroads square")

      assert %{outcome: {:ok, _}} = TalesForge.Game.slash_command(s.id, me, "/go weary pilgrim")

      world = Sessions.get_session!(s.id).world_state
      assert world["location_id"] == "weary_pilgrim"
      assert "marta_kellen" in world["present_npcs"]
    end

    # #470 retest (session 8a9dbde9): Marta has no meal in stock, so
    # nothing moves and the GM is told.
    test "turn 6: 'I order a meal' from Marta, who sells none: nothing moves" do
      s = session("crossroads_ledger", "weary_pilgrim", ["marta_kellen"])
      buy = %SingleAction{action_type: :buy, target: "marta_kellen", parameters: %{}}

      {world, _handler} = play(s, "I order a meal.", buy)

      assert world["character"]["coins"] == s.world_state["character"]["coins"]
      assert gm_prompt() =~ "The server refused this trade"
    end
  end

  defp gm_prompt do
    assert_received {:gm_prompt, text}
    text
  end

  describe "Gentry's v195 retest sessions 141e1b85 and 1c82f268 (2026-10-13), Jev readings as recorded" do
    test "141e1b85 turn 1: /go old mill from the inn is rejected" do
      s = session("crossroads_ledger", "weary_pilgrim", ["marta_kellen"])
      me = TalesForge.Game.Chronicle.Cast.player(s.id)
      said = TalesForge.Game.slash_command(s.id, me, "/go old mill")

      assert {:refused, reason} = said.outcome
      assert reason =~ "there's no old mill you know of"
      assert Sessions.get_session!(s.id).world_state["location_id"] == "weary_pilgrim"
    end

    test "1c82f268 turn 2: /go old mill from the square is rejected" do
      s = session("crossroads_ledger", "crossroads_square", ["worried_merchant"])
      me = TalesForge.Game.Chronicle.Cast.player(s.id)

      assert %{outcome: {:ok, _}} =
               TalesForge.Game.slash_command(s.id, me, "/go crossroads square")

      said = TalesForge.Game.slash_command(s.id, me, "/go old mill")

      assert {:refused, reason} = said.outcome
      assert reason =~ "there's no old mill you know of"
      assert Sessions.get_session!(s.id).world_state["location_id"] == "crossroads_square"
    end

    test "141e1b85 turn 2: /go weary pilgrim in the inn is refused, and the character stays" do
      s = session("crossroads_ledger", "weary_pilgrim", ["marta_kellen"])
      me = TalesForge.Game.Chronicle.Cast.player(s.id)
      said = TalesForge.Game.slash_command(s.id, me, "/go weary pilgrim")

      assert {:refused, reason} = said.outcome
      assert reason =~ "you are already at The Weary Pilgrim"
      assert Sessions.get_session!(s.id).world_state["location_id"] == "weary_pilgrim"
    end

    test "1c82f268 turn 1: /go crossroads square from the inn moves" do
      s = session("crossroads_ledger", "weary_pilgrim", ["marta_kellen"])
      me = TalesForge.Game.Chronicle.Cast.player(s.id)

      assert %{outcome: {:ok, _}} =
               TalesForge.Game.slash_command(s.id, me, "/go crossroads square")

      assert Sessions.get_session!(s.id).world_state["location_id"] == "crossroads_square"
    end

    test "141e1b85 turn 4: 'I buy a meal' (Jev: no target) with no meal for sale moves nothing" do
      s = session("crossroads_ledger", "weary_pilgrim", ["marta_kellen"])
      buy = %SingleAction{action_type: :buy, target: nil, parameters: %{}}

      {world, _handler} = play(s, "I buy a meal", buy)

      assert world["character"]["coins"] == s.world_state["character"]["coins"]
      assert gm_prompt() =~ "The server refused this trade"
    end
  end
end
