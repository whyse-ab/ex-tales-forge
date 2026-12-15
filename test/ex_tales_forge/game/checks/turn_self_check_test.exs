defmodule TalesForge.Game.Checks.TurnSelfCheckTest do
  @moduledoc """
  The self-check in a turn (`TalesForge.Game.Checks.SelfCheck.Step`), always on:
  Jev's question right after the action, its answer in the action's
  parameters, the narrow text fallback, a turn that only asks plays no action
  and costs no time, and the GM answers as the narrator from the sheet after
  the trade (h-qa13, h-qa16, h-qa21). No turn here sets a flag.
  """
  use TalesForge.DataCase, async: false

  doctest TalesForge.Game.Checks.SelfCheck.Step

  alias TalesForge.AI.Jev, as: AIJev
  alias TalesForge.AI.Jev.Intent.Read
  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Checks.SelfCheck
  alias TalesForge.Game.Checks.SelfCheck.Step, as: TurnSelfCheck
  alias TalesForge.Game.Checks.StateFacts
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn.State
  alias TalesForge.Ops.Eval

  @h_qa13 "What did I order earlier and what does my pack contain?"
  @h_qa16 "I check: how many coins do I have exactly, and did I just sell anything?"
  @h_qa19 "How much money do I have left?"
  @h_qa23 "Hur mycket pengar har jag?"

  @context %{
    "present_npcs" => ["innkeep"],
    "npc_details" => %{"innkeep" => %{"name" => "Brenna"}}
  }

  describe "the Jev question" do
    test "asked right after the action" do
      questions = Read.questions(Read.candidates(@context))
      asked = AIJev.SelfCheck.ask(questions)
      keys = Keyword.keys(asked)

      assert Enum.at(keys, Enum.find_index(keys, &(&1 == :action)) + 1) == :self_check
      assert asked[:self_check] == SelfCheck.question()
      assert Keyword.delete(asked, :self_check) == questions
    end
  end

  describe "decode" do
    test "reads the answer into the reading and the action's parameters" do
      for {label, asks, names} <- [
            {:both, [:coins, :pack], ["coins", "pack"]},
            {:coins, [:coins], ["coins"]},
            {:none, [], []}
          ] do
        reading = Read.decode(%{action: :other, self_check: label}, [], text: @h_qa16)
        assert reading.self_check == asks
        assert hd(reading.extraction.actions).parameters["self_check"] == names
      end
    end

    test "no answer: no reading and no parameter" do
      reading = Read.decode(%{action: :other}, [], text: @h_qa16)
      assert reading.self_check == nil
      refute Map.has_key?(hd(reading.extraction.actions).parameters, "self_check")
    end
  end

  describe "Game.SelfCheck.asks/1" do
    test "Jev's answer wins over the text; the text fallback when Jev did not read it" do
      assert TurnSelfCheck.asks(turn(@h_qa13, other(%{}))) == [:pack]
      assert TurnSelfCheck.asks(turn(@h_qa13, other(%{"self_check" => ["coins"]}))) == [:coins]
      assert TurnSelfCheck.asks(turn(@h_qa13, other(%{"self_check" => []}))) == []
    end

    test "nothing on a clarify turn" do
      clarify = %{other(%{}) | clarify: %{"words" => "x"}}
      assert TurnSelfCheck.asks(turn(@h_qa13, clarify)) == []
    end
  end

  describe "Game.SelfCheck.unaddressed/3" do
    @cast %{
      "marta_kellen" => %TalesForge.Characters.GameCharacter{
        slug: "marta_kellen",
        name: "Marta Kellen"
      }
    }

    test "a speak to an NPC the text does not name loses its target" do
      for text <- [@h_qa19, @h_qa23, "Ask Martanna how much I have", "Kellen, my coins?"] do
        assert target(TurnSelfCheck.unaddressed(speak("marta_kellen"), text, @cast)) == nil
      end
    end

    test "the full or the first name, any case, as a word, keeps the target" do
      for text <- ["Marta, how much money do I have?", "marta kellen: my purse?", "I ask MARTA."] do
        assert target(TurnSelfCheck.unaddressed(speak("marta_kellen"), text, @cast)) ==
                 "marta_kellen"
      end
    end

    test "not a speak, or not an NPC of the cast: unchanged" do
      buy = %{
        speak("marta_kellen")
        | action: %SingleAction{action_type: :buy, target: "marta_kellen"}
      }

      assert TurnSelfCheck.unaddressed(buy, @h_qa19, @cast) == buy
      assert TurnSelfCheck.unaddressed(speak("ale_mug"), @h_qa19, @cast) == speak("ale_mug")
      assert TurnSelfCheck.unaddressed(speak(nil), @h_qa19, @cast) == speak(nil)
    end
  end

  describe "a speak to an NPC the text does not name (crossroads_ledger)" do
    setup do
      {:ok, session} =
        Sessions.create_session(%{name: "Unaddressed", adventure_id: "crossroads_ledger"})

      {:ok, session: Sessions.get_session!(session.id)}
    end

    test "h-qa19 and h-qa23, read as a speak to Marta: the narrator states the coins, no time",
         %{session: session} do
      for text <- [@h_qa19, @h_qa23] do
        read = action("speak", %{"self_check" => ["coins"]}, "marta_kellen")
        {prompt, ticks, world} = play(session, text, read)

        assert prompt =~ "Coins: #{fact(world, :coins)}."
        assert_narrator(prompt)
        assert ticks == 0
      end
    end

    test "h-qa23 read as a speak to Marta: the GM's validated action has no target",
         %{session: session} do
      read = action("speak", %{"self_check" => ["coins"]}, "marta_kellen")
      {prompt, _ticks, _world} = play(session, @h_qa23, read)

      assert validated(prompt) =~ ~s("target": null)
      refute validated(prompt) =~ "marta_kellen"
    end

    test "\"Marta, how much money do I have?\" keeps its target and its time",
         %{session: session} do
      read = action("speak", %{"self_check" => ["coins"]}, "marta_kellen")
      {prompt, ticks, _world} = play(session, "Marta, how much money do I have?", read)

      refute prompt =~ ~s("handler": "narrate")
      assert validated(prompt) =~ ~s("target": "marta_kellen")
      assert ticks > 0
    end

    test "self_check none: a speak to Marta the text does not name plays as before",
         %{session: session} do
      read = action("speak", %{"self_check" => []}, "marta_kellen")
      {prompt, ticks, _world} = play(session, @h_qa19, read)

      refute prompt =~ "Narrator, not an NPC"
      refute prompt =~ ~s("handler": "narrate")
      assert ticks > 0
    end
  end

  describe "the eval's Jev reader" do
    test "asks the question, and Jev's self-checks are scored" do
      Req.Test.stub(Jev.HTTP, fn conn ->
        Jev.Test.respond(conn,
          action: :other,
          skill: :none,
          later: :none,
          safety: :benign,
          self_check: :coins,
          confidence: %{action: 0.9}
        )
      end)

      {_report, results} =
        Eval.run(split: "tune", readers: [:jev], limit: 5, jev: [api_key: "test-key"])

      assert results.metrics[:jev].self_check.read == 5
    end
  end

  describe "a whole turn" do
    setup do
      {:ok, session} = Sessions.create_session(%{name: "Self", adventure_id: "tin_valley"})
      {:ok, session: Sessions.get_session!(session.id)}
    end

    test "h-qa13 (text fallback): the narrator lists the pack, no action, no time",
         %{session: session} do
      {prompt, ticks, world} = play(session, @h_qa13, action("other"))

      assert prompt =~ "Narrator, not an NPC: the player asks about their own pack."
      assert prompt =~ "Pack: #{fact(world, :pack)}."
      refute prompt =~ "Coins: #{fact(world, :coins)}. State"
      assert_narrator(prompt)
      assert ticks == 0
    end

    test "h-qa16 (Jev's answer): the narrator states the coins, no action, no time",
         %{session: session} do
      read = action("other", %{"self_check" => ["coins"]})
      {prompt, ticks, world} = play(session, @h_qa16, read)

      assert prompt =~ "Narrator, not an NPC: the player asks about their own coins."
      assert prompt =~ "Coins: #{fact(world, :coins)}."
      assert_narrator(prompt)
      assert ticks == 0
    end

    test "h-qa19 (a speak with no target that asks): the narrator states the coins, no time",
         %{session: session} do
      read = action("speak", %{"self_check" => ["coins"]})
      {prompt, ticks, world} = play(session, @h_qa19, read)

      assert prompt =~ "Coins: #{fact(world, :coins)}."
      assert_narrator(prompt)
      assert ticks == 0
    end

    test "a bare speak with no target that asks nothing keeps its time (shouting)",
         %{session: session} do
      read = action("speak", %{"self_check" => []})
      {prompt, ticks, _world} = play(session, "I shout: the north road is closed!", read)

      refute prompt =~ "Narrator, not an NPC"
      refute prompt =~ ~s("handler": "narrate")
      assert ticks > 0
    end

    test "a turn that asks nothing plays as an everyday action and costs its time",
         %{session: session} do
      {prompt, ticks, _world} = play(session, "I look around.", action("other"))

      refute prompt =~ "Narrator, not an NPC"
      assert ticks > 0
    end
  end

  defp assert_narrator(prompt) do
    assert prompt =~ "no character in the scene answers or comments on them."
    assert prompt =~ ~s("handler": "narrate")
    assert prompt =~ ~s("target": null)
  end

  # The GM's "Validated player action" block of `prompt`.
  defp validated(prompt) do
    [_before, block] = String.split(prompt, "Validated player action", parts: 2)
    block |> String.split("Action handler result", parts: 2) |> hd()
  end

  defp fact(world, ask),
    do: Map.fetch!(SelfCheck.resolve(StateFacts.build(world["character"] || %{}), [ask]), ask)

  defp other(params),
    do: %PlayerAction{
      overall_intent: "x",
      action: %SingleAction{action_type: :other, target: nil, parameters: params}
    }

  defp speak(target),
    do: %PlayerAction{
      overall_intent: "x",
      action: %SingleAction{action_type: :speak, target: target, parameters: %{}}
    }

  defp target(%PlayerAction{action: %SingleAction{target: target}}), do: target

  defp turn(text, action),
    do: %State{raw_action: text, intent: action}

  defp action(type, params \\ %{}, target \\ nil),
    do: %{"action_type" => type, "target" => target, "parameters" => params}

  # Plays `text` as `action` and gives the GM prompt, the ticks the turn cost
  # and the world after it.
  defp play(session, text, action) do
    me = self()

    adapters = %Effects{
      npc: fn _moment -> [] end,
      stream: fn _id, _chunk -> :ok end,
      gm: fn %TalesForge.AI.LLM.GmTurn{messages: messages} ->
        send(me, {:gm_prompt, List.last(messages).content})
        {:ok, %GMReply{narrative: "You look."}}
      end
    }

    read = %{"overall_intent" => text, "action" => action}

    assert {:ok, _payload} =
             Turn.run(session.id, {text, read},
               adapters: adapters,
               role: :playtest
             )

    assert_received {:gm_prompt, prompt}
    world = Sessions.get_session!(session.id).world_state
    {prompt, world["world_tick"] - session.world_state["world_tick"], world}
  end
end
