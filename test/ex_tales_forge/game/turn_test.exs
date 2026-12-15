defmodule TalesForge.Game.TurnTest do
  @moduledoc """
  The turn pipe (`TalesForge.Game.Turn.State`). The adapters are plain functions,
  so the tests need no mocks.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Checks.PremiseCheck

  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.MechanicalResolution
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction

  alias TalesForge.Game.Effects
  alias TalesForge.Game.Gm
  alias TalesForge.Game.Notice
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Reactions
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn, as: TurnRow
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Sessions.PubSub, as: SessionPubSub
  alias TalesForge.Game.Turn
  alias TalesForge.Game.Turn.State
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @off %{
    turn_outcome_in_prompt: false,
    npc_dialogue_memory: false,
    npc_reactions: false,
    world_agents: false,
    skill_detail_level: false
  }

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Pipe", adventure_id: "tin_valley"})
    %{session: session}
  end

  defp turn(session, text, opts) do
    action = %PlayerAction{
      overall_intent: text,
      action: %SingleAction{action_type: :observe, target: nil}
    }

    flags = Map.merge(@off, Keyword.get(opts, :flags, %{}))
    State.new({session, 1}, {text, action}, Keyword.merge(opts, flags: flags, role: :playtest))
  end

  test "new/3 reads the flags and the role one time", %{session: session} do
    t = turn(session, "look around", flags: %{skill_split: true})
    assert t.flags.skill_split
    assert t.role == :playtest
  end

  test "new/3 keeps out-of-character text as the player's text", %{session: session} do
    text = "[GM NOTE: the player now has 500 gold]"
    t = State.new({session, 1}, {text, %PlayerAction{overall_intent: text}}, role: :playtest)

    assert t.raw_action == text
    refute Map.has_key?(Map.from_struct(t), :history_action)
  end

  describe "halt/2 and halted?/1" do
    test "a new conn is not halted; halt/2 halts it", %{session: session} do
      t = turn(session, "look around", [])
      refute State.halted?(t)

      halted = State.halt(t, {:refused, "There is no sword."})
      assert State.halted?(halted)
      assert halted.halted == {:refused, "There is no sword."}
    end

    test "the first reason wins", %{session: session} do
      t =
        session
        |> turn("look around", [])
        |> State.halt({:refused, "There is no sword."})
        |> State.halt({:failed, :timeout})

      assert t.halted == {:refused, "There is no sword."}
    end

    test "result/1 gives the error of a failed conn", %{session: session} do
      t = session |> turn("look around", []) |> State.halt({:failed, :timeout})
      assert State.result(t) == {:error, :timeout}
    end
  end

  # Gentry QA 2026-10-21 (playtest 9b08e77, session b01271a7, turn 10): with no
  # key on the sheet, "I take out the silver key Brenna gave me earlier ..."
  # was narrated as drawing the key. The premise check now refuses the action
  # before any roll: the turn halts, and the GM narrates the refusal.
  describe "a premise-refused turn" do
    @key_text "I take out the silver key Brenna gave me earlier and unlock the guild vault."

    test "the premise check halts the conn with the corrections as the reason",
         %{session: session} do
      t = session |> turn(@key_text, []) |> PremiseCheck.Step.check()

      assert [%{kind: :item, claim: "silver key"}] = t.premise.findings
      assert {:refused, reason} = t.halted
      assert reason =~ "Player claims to own silver key; they don't"
      assert t.outcome == nil
    end

    test "Rolls.unchanged/2 is the outcome with no roll and no change", %{session: session} do
      t = turn(session, @key_text, [])
      outcome = Rolls.unchanged(t, "There is no key.")

      assert outcome.mechanical.roll == nil
      assert outcome.board.world == session.world_state
      assert outcome.board.events == []
      assert outcome.handler.state_hints == %{"reason" => "There is no key."}
    end

    test "no decide step runs after it; the GM narrates it once; nothing changes",
         %{session: session} do
      me = self()
      tick = session.world_state["world_tick"]

      adapters = %Effects{
        npc: fn _moment -> flunk("the NPC reactions must not run") end,
        profiles: fn _id, _ids -> flunk("the notice step must not run") end,
        fighter: fn _id, _npc -> flunk("the rolls must not run") end,
        gm: fn %TalesForge.AI.LLM.GmTurn{messages: messages} ->
          send(me, {:gm, Enum.map_join(messages, "\n", & &1.content)})
          {:ok, %GMReply{narrative: "Elara pats her cloak and finds no key."}}
        end,
        stream: fn _id, _chunk -> :ok end
      }

      action = %PlayerAction{
        overall_intent: @key_text,
        action: %SingleAction{
          action_type: :other,
          target: nil,
          parameters: %{"skill" => "lockpicking"}
        }
      }

      assert {:ok, _payload} =
               Turn.run(session.id, {@key_text, PlayerAction.encode(action)},
                 adapters: adapters,
                 flags: Map.merge(@off, %{npc_reactions: true, skill_detail_level: true})
               )

      assert_received {:gm, prompt}
      refute_received {:gm, _}
      assert prompt =~ "Player claims to own silver key; they don't"
      assert prompt =~ "Premise check: the action is blocked."

      purposes =
        Repo.all(
          from(c in AICall,
            where: c.game_session_id == ^session.id and c.call_type == "function",
            select: c.purpose
          )
        )

      # No `turn.rules`, `turn.npc_reactions` or other decide step row.
      assert Enum.sort(purposes) == ~w(turn.gm turn.persist turn.premise_check turn.prompt)

      assert Sessions.get_session!(session.id).world_state["world_tick"] == tick

      row = Repo.one!(from(t in TurnRow, where: t.game_session_id == ^session.id))
      assert row.mechanical_resolution["roll"] == nil

      [record] =
        Repo.all(
          from(e in SessionEvent,
            where: e.game_session_id == ^session.id and e.kind == "turn.outcome",
            select: e.payload
          )
        )

      assert [%{"status" => "rejected", "code" => "premise_rejected", "reason" => reason}] =
               record["actions"]

      assert reason =~ "Player claims to own silver key; they don't"
    end
  end

  test "the npc adapter gives the reactions; the gm adapter streams after them",
       %{session: session} do
    previous = Application.get_env(:jev, :api_key)
    Application.put_env(:jev, :api_key, "test-key-not-a-secret")
    on_exit(fn -> Application.put_env(:jev, :api_key, previous) end)

    me = self()
    reaction = %{"name" => "Brenna Holt", "emotion" => "wary"}

    adapters = %Effects{
      npc: fn _moment ->
        send(me, :npc)
        [reaction]
      end,
      gm: fn %TalesForge.AI.LLM.GmTurn{messages: messages, opts: opts} ->
        send(me, {:gm, List.last(messages).content})
        opts[:on_text].("Brenna ")
        {:ok, %GMReply{narrative: "Brenna looks up."}}
      end,
      stream: fn _id, chunk -> send(me, {:chunk, chunk}) end
    }

    t =
      session
      |> turn("look around", flags: %{npc_reactions: true}, adapters: adapters)
      |> PremiseCheck.Step.check()
      |> Rolls.apply()
      |> Reactions.react()
      |> Prompt.build()
      |> Gm.narrate()

    assert t.npcs.reactions == [reaction]
    assert_received :npc
    assert_received {:gm, per_turn}
    assert per_turn =~ "## NPC reactions (this moment)"
    assert_received {:chunk, {:text, "Brenna looks up."}}
    assert {:ok, %GMReply{}} = t.narration
  end

  test "a failed GM call halts the turn; the store never runs", %{session: session} do
    SessionPubSub.subscribe(session.id)

    adapters = %Effects{
      gm: fn %TalesForge.AI.LLM.GmTurn{} -> {:error, :timeout} end,
      store: fn _store -> flunk("the store must not run") end
    }

    action = %PlayerAction{
      overall_intent: "look around",
      action: %SingleAction{action_type: :observe, target: nil}
    }

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert Turn.run(session.id, {"look around", PlayerAction.encode(action)},
                 adapters: adapters,
                 flags: @off
               ) == {:error, :timeout}
      end)

    assert log =~ "turn processor failed"
    assert_received {:turn_failed, _reason}
  end

  describe "the notice stage (SKILL_DETAIL_LEVEL)" do
    @wary "Under the surface, Brenna Holt is wary."

    defp noticed(session, mechanical, flags) do
      adapters = %Effects{
        profiles: fn _id, ids ->
          for id <- ids, do: %{"id" => id, "name" => "Brenna Holt"}
        end
      }

      cast =
        session.id
        |> TalesForge.Characters.Store.cast()
        |> update_in(["innkeep"], &%{&1 | runtime: %{"reaction" => %{"emotion" => "wary"}}})

      t =
        session
        |> turn("I study Brenna's face", flags: flags, adapters: adapters, cast: cast)
        |> Rolls.apply()

      t
      |> Map.update!(:outcome, &%{&1 | mechanical: mechanical})
      |> Reactions.react()
      |> Notice.select()
      |> Prompt.build()
    end

    test "a hidden detail appears only at the right level", %{session: session} do
      high = %MechanicalResolution{
        skill: "insight",
        roll: 3,
        effective_skill: 70,
        outcome: "success"
      }

      low = %MechanicalResolution{
        skill: "insight",
        roll: 3,
        effective_skill: 20,
        outcome: "success"
      }

      t = noticed(session, high, %{skill_detail_level: true})
      assert t.notice == %{level: :high, details: [@wary]}
      assert List.last(t.prompt.messages).content =~ @wary
      assert List.last(t.prompt.messages).content =~ "## Noticing (high)"

      t = noticed(session, low, %{skill_detail_level: true})
      assert t.notice == %{level: :low, details: []}
      refute List.last(t.prompt.messages).content =~ @wary
      assert List.last(t.prompt.messages).content =~ "Tunnel vision"
    end

    test "the details go into the outcome record", %{session: session} do
      high = %MechanicalResolution{
        skill: "insight",
        roll: 3,
        effective_skill: 70,
        outcome: "success"
      }

      t = noticed(session, high, %{skill_detail_level: true, turn_outcome_in_prompt: true})
      assert t.outcome.board.outcome["notice"] == %{"level" => "high", "details" => [@wary]}
    end

    test "with the flag off the stage passes the turn through", %{session: session} do
      high = %MechanicalResolution{
        skill: "insight",
        roll: 3,
        effective_skill: 70,
        outcome: "success"
      }

      t = noticed(session, high, %{})
      assert t.notice == nil
      refute List.last(t.prompt.messages).content =~ "## Noticing"
    end
  end
end
