defmodule TalesForge.CharacterCreation.ConversationTest do
  # The scripted GM keeps its replies in :persistent_term, so not async.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterCreation.Conversation.StubAdapter
  alias TalesForge.CreationGmStub

  defp say!(conversation, text) do
    {:ok, conversation} = Conversation.player_says(conversation, text)
    conversation
  end

  test "a new conversation is the fixed opening line, free of any call" do
    c = Conversation.new("tin_valley")
    assert c.turns == [{:gm, "Here begins a tale. Who will you be?"}]
    assert c.player_turns == 0 and c.agreed == nil
    refute Conversation.closed?(c)
  end

  describe "player_says/2" do
    test "stores the trimmed line and counts it" do
      c = Conversation.new("tin_valley") |> say!("  A miner.  ")
      assert List.last(c.turns) == {:player, "A miner."}
      assert c.player_turns == 1
    end

    test "cuts a long line and refuses an empty one" do
      c = Conversation.new("tin_valley") |> say!(String.duplicate("a", 900))
      assert {:player, line} = List.last(c.turns)
      assert String.length(line) == 500
      assert Conversation.player_says(c, "   ") == {:error, :empty}
    end

    test "stops at the cap of 24 lines, and not a line before" do
      max = Conversation.max_player_turns()
      assert max == 24

      c = Enum.reduce(1..(max - 1), Conversation.new("tin_valley"), &say!(&2, "line #{&1}"))
      refute Conversation.closed?(c)

      c = say!(c, "the last line")
      assert Conversation.closed?(c)
      assert Conversation.player_says(c, "one more") == {:error, :closed}
    end
  end

  describe "answer/2" do
    test "an ask adds the GM's question and keeps the slip" do
      CreationGmStub.install([CreationGmStub.ask("Which road?")])
      c = Conversation.new("tin_valley") |> say!("I am a miner.")
      answered = Conversation.answer(c, adapter: CreationGmStub, draft_id: "draft-1")

      assert List.last(answered.turns) == {:gm, "Which road?"}
      assert answered.slip == c.slip and answered.agreed == nil
      refute Conversation.closed?(answered)

      assert_received {:creation_gm_request,
                       %{draft_id: "draft-1", adventure_id: "tin_valley", turns_left: 23} =
                         request}

      assert {:player, "I am a miner."} in request.turns
    end

    test "an accept fills the slip and keeps the talk open" do
      CreationGmStub.install([CreationGmStub.accept()])
      c = Conversation.new("tin_valley") |> say!("I am Senn, a miner.")
      answered = Conversation.answer(c, adapter: CreationGmStub)

      assert answered.slip.name == "Senn"
      assert answered.slip.line == "A quiet hand off the west road."
      assert answered.agreed.paragraph =~ "Senn came off the west road"
      refute Conversation.closed?(answered)
      assert {:ok, _} = Conversation.player_says(answered, "I wear a green cloak.")
    end

    test "a rejected reply is tried once more, and each rejection is logged" do
      CreationGmStub.install([
        CreationGmStub.accept(%{"people" => "dragon"}),
        CreationGmStub.ask()
      ])

      c = Conversation.new("tin_valley") |> say!("Hello")

      log =
        capture_log(fn ->
          answered = Conversation.answer(c, adapter: CreationGmStub, draft_id: "d-9")
          assert List.last(answered.turns) == {:gm, "Where did you come from?"}
        end)

      assert log =~ "creation_gm rejected reason=unknown_id:people draft=d-9 try=1"
      refute log =~ "try=2"
    end

    test "two rejections give the fixed apology and the player's last line stays" do
      bad = [
        CreationGmStub.accept(%{"str" => 18}),
        %{"move" => "refuse", "say" => "No."}
      ]

      CreationGmStub.install(bad)
      c = Conversation.new("tin_valley") |> say!("A dragon, please.")

      log =
        capture_log(fn ->
          answered = Conversation.answer(c, adapter: CreationGmStub)
          send(self(), {:answered, answered})
        end)

      assert_received {:answered, answered}
      assert log =~ "reason=numeric_key:str"
      assert log =~ "reason=refuse_without_alternative"
      assert {:player, "A dragon, please."} in answered.turns
      assert {:gm, "The thread slipped" <> _} = List.last(answered.turns)
      assert answered.slip == c.slip and answered.agreed == nil
      assert answered.player_turns == 1
    end

    test "an adapter error counts as a rejection" do
      CreationGmStub.install([{:error, :timeout}, {:error, :timeout}])
      c = Conversation.new("tin_valley") |> say!("Hello")

      log =
        capture_log(fn ->
          send(self(), {:answered, Conversation.answer(c, adapter: CreationGmStub)})
        end)

      assert log =~ "reason=adapter_error"
      assert_received {:answered, %Conversation{turns: turns}}
      assert {:player, "Hello"} in turns
    end

    test "the stub asks once, then accepts, with ids from the player's words" do
      c = Conversation.new("tin_valley") |> say!("I am Senn, a dwarf who was a miner.")
      c = Conversation.answer(c, adapter: StubAdapter)
      assert c.agreed == nil
      assert {:gm, "What name are you known by" <> _} = List.last(c.turns)

      c = c |> say!("Off the west road.") |> Conversation.answer(adapter: StubAdapter)
      assert c.agreed.people_id == "dwarf"
      assert c.agreed.origin_id == "miner"
      assert c.slip.name == "Senn"
    end

    test "the stub gives the same reply for the same input" do
      c =
        Conversation.new("crossroads_ledger")
        |> say!("Hi")
        |> say!("An elf, a scholar. Call me Sela.")

      request = %{turns: c.turns, canon: TalesForge.Game.WorldCanon.load("crossroads_ledger")}
      assert StubAdapter.propose(request) == StubAdapter.propose(request)

      assert {:ok, %{"people" => "elf", "origin" => "scholar", "name" => "Sela"}} =
               StubAdapter.propose(request)
    end

    test "the stub asks for a name instead of accepting without one" do
      c = Conversation.new("tin_valley") |> say!("Hi") |> say!("An elf, a scholar.")
      request = %{turns: c.turns, canon: TalesForge.Game.WorldCanon.load("tin_valley")}

      assert {:ok, %{"move" => "ask", "say" => "What name shall I write" <> _}} =
               StubAdapter.propose(request)
    end
  end

  describe "the open talk after the core is agreed" do
    defp agreed_talk(overrides \\ %{}) do
      CreationGmStub.install([CreationGmStub.accept(overrides)])
      c = Conversation.new("tin_valley") |> say!("I am Senn, a human.")
      Conversation.answer(c, adapter: CreationGmStub)
    end

    defp later(talk, reply, line \\ "I wear a green cloak.") do
      CreationGmStub.install([reply])
      talk |> say!(line) |> Conversation.answer(adapter: CreationGmStub)
    end

    test "a later accept folds new detail into the slip and the paragraph" do
      c =
        agreed_talk()
        |> later(
          CreationGmStub.accept(%{
            "paragraph" => "Senn came off the west road in a green cloak.",
            "appearance" => "A green cloak, patched at the elbow.",
            "personality" => "Wary, with a dry humour."
          })
        )

      assert c.agreed.paragraph =~ "green cloak"
      assert c.agreed.appearance == "A green cloak, patched at the elbow."
      assert c.slip.appearance == "A green cloak, patched at the elbow."
      assert c.slip.personality == "Wary, with a dry humour."
      refute Conversation.closed?(c)
    end

    test "the request carries what is agreed, so the GM can fold each line in" do
      c = agreed_talk()
      assert c.agreed.name == "Senn"
      _ = later(c, CreationGmStub.accept())

      assert_received {:creation_gm_request, %{agreed: %{name: "Senn", people_id: "human"}}}
    end

    for {key, field} <- [
          {"name", :name},
          {"people", :people_id},
          {"class", :class_id},
          {"origin", :origin_id},
          {"line", :line},
          {"paragraph", :paragraph}
        ] do
      test "a later accept with a null #{key} keeps the agreed #{key}" do
        c = agreed_talk()
        before = Map.fetch!(c.agreed, unquote(field))
        assert before

        c =
          later(
            c,
            CreationGmStub.accept(%{unquote(key) => nil, "appearance" => "A green cloak."})
          )

        assert Map.fetch!(c.agreed, unquote(field)) == before
        assert c.agreed.appearance == "A green cloak."
      end
    end

    test "a later accept with only the detail is not rejected: the agreed core completes it" do
      c = agreed_talk()

      c =
        later(c, %{"move" => "accept", "say" => "Noted.", "appearance" => "A green cloak."})

      assert c.agreed.name == "Senn" and c.agreed.paragraph =~ "Senn came off"
      assert c.agreed.appearance == "A green cloak."
      assert {:gm, "Noted."} = List.last(c.turns)
    end

    test "a first accept still needs the whole core" do
      CreationGmStub.install([
        CreationGmStub.accept(%{"people" => nil}),
        CreationGmStub.accept(%{"people" => nil})
      ])

      c = Conversation.new("tin_valley") |> say!("I am Senn.")

      capture_log(fn ->
        c = Conversation.answer(c, adapter: CreationGmStub)
        assert c.agreed == nil
        assert {:gm, "The thread slipped" <> _} = List.last(c.turns)
      end)
    end

    test "an ask or a refusal after the core is agreed leaves the agreement as it was" do
      c = agreed_talk()

      asked = later(c, CreationGmStub.ask("What colour is the cloak?"))
      assert asked.agreed == c.agreed

      refused =
        later(c, %{"move" => "refuse", "say" => "No dragons here.", "alternative" => "human"})

      assert refused.agreed == c.agreed
      assert {:gm, "No dragons here."} = List.last(refused.turns)
    end

    test "at the cap with the core agreed the talk is closed and still agreed" do
      c = agreed_talk()
      c = %{c | player_turns: Conversation.max_player_turns() - 1}
      c = later(c, CreationGmStub.accept())

      assert Conversation.closed?(c)
      assert c.agreed.name == "Senn"
      assert Conversation.player_says(c, "one more") == {:error, :closed}
    end
  end

  describe "a spend cap" do
    test "is not retried: the GM rests, the player's line stays, one call was made" do
      CreationGmStub.install([{:error, {:spend_cap, :draft}}, CreationGmStub.accept()])
      c = Conversation.new("tin_valley") |> say!("Hello")

      log =
        capture_log(fn ->
          send(
            self(),
            {:answered, Conversation.answer(c, adapter: CreationGmStub, draft_id: "d-1")}
          )
        end)

      assert log =~ "reason=spend_cap:draft draft=d-1 try=1"
      refute log =~ "try=2"
      assert_received {:answered, %Conversation{turns: turns, agreed: nil, slip: slip}}
      assert {:player, "Hello"} in turns
      assert {:gm, "The Game Master is resting" <> _} = List.last(turns)
      assert slip == Conversation.new("tin_valley").slip
      assert_received {:creation_gm_request, _}
      refute_received {:creation_gm_request, _}
    end
  end

  test "apologise/1 adds only the apology" do
    c = Conversation.new("tin_valley") |> say!("Hello") |> Conversation.apologise()
    assert length(c.turns) == 3
    assert c.player_turns == 1
  end
end
