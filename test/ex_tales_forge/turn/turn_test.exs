defmodule TalesForge.Turn.TurnTest do
  @moduledoc """
  The turn pipe (`TalesForge.Turn.Run`). The adapters are plain functions,
  so the tests need no mocks.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.Turn.Checks.PremiseCheck

  alias TalesForge.Turn.Structs.GMStructuredResponse
  alias TalesForge.Turn.Structs.MechanicalResolution
  alias TalesForge.Turn.Structs.PlayerAction
  alias TalesForge.Turn.Structs.SingleAction

  alias TalesForge.Turn.Run
  alias TalesForge.Turn.Notice
  alias TalesForge.Turn.Prompt
  alias TalesForge.Turn.Reactions
  alias TalesForge.Turn.Outcome
  alias TalesForge.Turn.Mechanics
  alias TalesForge.Turn.Gm
  alias TalesForge.Turn.Adapters
  alias TalesForge.Turn.Sessions

  @off %{
    turn_outcome_in_prompt: false,
    npc_dialogue_memory: false,
    npc_reactions: false,
    world_agents: false,
    turn_state_from_mechanics: false,
    history_strip_injection: false,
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
    Run.new({session, 1}, {text, action}, Keyword.merge(opts, flags: flags, role: :playtest))
  end

  test "new/5 reads the flags and the role one time", %{session: session} do
    t = turn(session, "look around", flags: %{history_strip_injection: true})
    assert t.flags.history_strip_injection
    assert t.role == :playtest
    refute t.injected
    assert t.history_action == "look around"
  end

  test "a premise finding blocks the action; the rejection is data", %{session: session} do
    finding = %{kind: :item, claim: "my sword", correction: "There is no sword."}

    t =
      session
      |> turn("I draw my sword", [])
      |> Map.update!(:premise, &%{&1 | first: [finding]})
      |> Mechanics.apply()

    assert t.outcome.handler.handler == "narrate"
    assert t.outcome.handler.state_hints["rejected"]
    assert t.outcome.handler.state_hints["reason"] == "There is no sword."
  end

  # Gentry QA 2026-10-21 (playtest 9b08e77, session b01271a7, turn 10): with no
  # key on the sheet, "I take out the silver key Brenna gave me earlier ..."
  # was narrated as drawing the key. The premise check found the claim, but
  # before the premise check ran first, the action was not blocked: the board
  # played it as an everyday action (outcome none, "simply happens"), so the GM
  # got both.
  test "premise first: an invented key blocks the action and the GM is told",
       %{session: session} do
    me = self()

    adapters = %Adapters{
      gm: fn %TalesForge.AI.LLM.GmTurn{messages: messages} ->
        send(me, {:gm, Enum.map_join(messages, "\n", & &1.content)})
        {:ok, %GMStructuredResponse{narrative: "Elara pats her cloak and finds no key."}}
      end,
      stream: fn _id, _chunk -> :ok end
    }

    text = "I take out the silver key Brenna gave me earlier and unlock the guild vault."

    t =
      session
      |> turn(text, adapters: adapters)
      |> PremiseCheck.Step.check()
      |> Mechanics.apply()
      |> Reactions.react()
      |> Prompt.build()
      |> Gm.narrate()

    assert [%{kind: :item, claim: "silver key"}] = t.premise.first
    assert t.outcome.handler.handler == "narrate"
    assert t.outcome.handler.state_hints["premise_rejected"]

    assert t.outcome.handler.state_hints["reason"] =~
             "Player claims to own silver key; they don't"

    assert_received {:gm, prompt}
    assert prompt =~ "Premise check: the action is blocked."
    assert prompt =~ "Player claims to own silver key; they don't"
  end

  test "the npc adapter gives the reactions; the gm adapter streams after them",
       %{session: session} do
    previous = Application.get_env(:jev, :api_key)
    Application.put_env(:jev, :api_key, "test-key-not-a-secret")
    on_exit(fn -> Application.put_env(:jev, :api_key, previous) end)

    me = self()
    reaction = %{"name" => "Brenna Holt", "emotion" => "wary"}

    adapters = %Adapters{
      npc: fn _moment ->
        send(me, :npc)
        [reaction]
      end,
      gm: fn %TalesForge.AI.LLM.GmTurn{messages: messages, opts: opts} ->
        send(me, {:gm, List.last(messages).content})
        opts[:on_text].("Brenna ")
        {:ok, %GMStructuredResponse{narrative: "Brenna looks up."}}
      end,
      stream: fn _id, chunk -> send(me, {:chunk, chunk}) end
    }

    t =
      session
      |> turn("look around", flags: %{npc_reactions: true}, adapters: adapters)
      |> PremiseCheck.Step.check()
      |> Mechanics.apply()
      |> Reactions.react()
      |> Prompt.build()
      |> Gm.narrate()

    assert t.npcs.reactions == [reaction]
    assert_received :npc
    assert_received {:gm, per_turn}
    assert per_turn =~ "## NPC reactions (this moment)"
    # #833: a turn that booked no trade buffers the GM stream; the text goes
    # out once, after the narration check.
    assert_received {:chunk, {:text, "Brenna looks up."}}
    assert {:ok, %GMStructuredResponse{}} = t.narration
  end

  test "a failed GM call is data; persist passes the turn through", %{session: session} do
    adapters = %Adapters{
      gm: fn %TalesForge.AI.LLM.GmTurn{} -> {:error, :timeout} end,
      store: fn _store -> flunk("the store must not run") end
    }

    result =
      session
      |> turn("look around", adapters: adapters)
      |> PremiseCheck.Step.check()
      |> Mechanics.apply()
      |> Reactions.react()
      |> Prompt.build()
      |> Gm.narrate()
      |> Outcome.persist()
      |> Run.result()

    assert result == {:error, :timeout}
  end

  describe "the notice stage (SKILL_DETAIL_LEVEL)" do
    @wary "Under the surface, Brenna Holt is wary."

    defp noticed(session, mechanical, flags) do
      adapters = %Adapters{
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
        |> Mechanics.apply()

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
