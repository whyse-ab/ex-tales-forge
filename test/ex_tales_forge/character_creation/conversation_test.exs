defmodule TalesForge.CharacterCreation.ConversationTest do
  # The scripted GM keeps its replies in :persistent_term, so not async.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias TalesForge.CharacterCreation.{Conversation, Parts, Turn}
  alias TalesForge.CharacterCreation.Conversation.StubAdapter
  alias TalesForge.CreationGmStub

  defp say!(conversation, text) do
    {:ok, conversation} = Conversation.player_says(conversation, text)
    conversation
  end

  test "a new conversation is the fixed opening line, free of any call" do
    c = Conversation.new("tin_valley")
    assert c.turns == [{:gm, "Here begins a tale. Who will you be?"}]
    assert c.player_turns == 0
    refute Map.has_key?(c, :agreed)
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
      assert answered.slip == c.slip
      refute Conversation.closed?(answered)

      assert_received {:creation_gm_request,
                       %{draft_id: "draft-1", adventure_id: "tin_valley", turns_left: 23} =
                         request}

      assert {:player, "I am a miner."} in request.turns
    end

    test "an accept fills the slip and keeps the talk open" do
      CreationGmStub.install([CreationGmStub.accept()])
      c = Conversation.new("tin_valley") |> say!("I am Senn, a miner.")
      {answered, proposal} = Conversation.reply(c, adapter: CreationGmStub)

      assert answered.slip.name == "Senn"
      assert answered.slip.line == "A quiet hand off the west road."
      assert proposal.paragraph =~ "Senn came off the west road"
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
      assert answered.slip == c.slip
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
      {c, %{move: :ask}} = Conversation.reply(c, adapter: StubAdapter)
      assert {:gm, "What name are you known by" <> _} = List.last(c.turns)

      {c, proposal} = c |> say!("Off the west road.") |> Conversation.reply(adapter: StubAdapter)
      assert proposal.move == :accept
      assert proposal.people_id == "dwarf"
      assert proposal.origin_id == "miner"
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

  describe "the open talk after the core is set (parts, no agreement)" do
    defp set_draft(overrides \\ %{}) do
      CreationGmStub.install([CreationGmStub.accept(overrides)])

      {:ok, draft} =
        Turn.said(TalesForge.CharacterCreation.new("tin_valley"), "I am Senn, a human.")

      Turn.answer(draft, adapter: CreationGmStub)
    end

    defp later(draft, reply, line \\ "I wear a green cloak.") do
      CreationGmStub.install([reply])
      {:ok, draft} = Turn.said(draft, line)
      Turn.answer(draft, adapter: CreationGmStub)
    end

    test "a later accept folds new detail into the slip and the paragraph part" do
      d =
        set_draft()
        |> later(
          CreationGmStub.accept(%{
            "paragraph" => "Senn came off the west road in a green cloak.",
            "appearance" => "A green cloak, patched at the elbow.",
            "personality" => "Wary, with a dry humour."
          })
        )

      assert Parts.value(d.parts, "paragraph") =~ "green cloak"
      assert d.conversation.slip.appearance == "A green cloak, patched at the elbow."
      assert d.conversation.slip.personality == "Wary, with a dry humour."
      refute Conversation.closed?(d.conversation)
    end

    test "the request carries the parts, so the GM can fold each line in" do
      d = set_draft()
      assert Parts.value(d.parts, "name") == "Senn"
      _ = later(d, CreationGmStub.accept())

      assert_received {:creation_gm_request,
                       %{parts: %{"name" => %{value: "Senn"}, "people" => %{value: "human"}}} =
                         request}

      refute Map.has_key?(request, :agreed)
    end

    for key <- ~w(name people class origin paragraph) do
      test "a later accept with a null #{key} keeps the #{key} part" do
        d = set_draft()
        before = Parts.value(d.parts, unquote(key))
        assert before

        d =
          later(
            d,
            CreationGmStub.accept(%{unquote(key) => nil, "appearance" => "A green cloak."})
          )

        assert Parts.value(d.parts, unquote(key)) == before
        assert d.conversation.slip.appearance == "A green cloak."
      end
    end

    test "a later accept with a null line keeps the slip's line" do
      d = set_draft() |> later(CreationGmStub.accept(%{"line" => nil}))
      assert d.conversation.slip.line == "A quiet hand off the west road."
    end

    test "an accept with only the detail keeps every part" do
      d = set_draft()

      after_detail =
        later(d, %{"move" => "accept", "say" => "Noted.", "appearance" => "A green cloak."})

      assert Map.delete(after_detail.parts, "appearance") == d.parts
      assert {:gm, "Noted."} = List.last(after_detail.conversation.turns)
    end

    test "an accept without the whole core is no longer refused: it writes what it holds" do
      CreationGmStub.install([CreationGmStub.accept(%{"people" => nil})])
      {:ok, d} = Turn.said(TalesForge.CharacterCreation.new("tin_valley"), "I am Senn.")
      d = Turn.answer(d, adapter: CreationGmStub)

      assert {:gm, "Then it is written."} = List.last(d.conversation.turns)
      assert Parts.value(d.parts, "name") == "Senn" and Parts.value(d.parts, "people") == nil
      refute Parts.ready?(d.parts)
    end

    test "an ask or a refusal after the core is set leaves the parts as they were" do
      d = set_draft()

      asked = later(d, CreationGmStub.ask("What colour is the cloak?"))
      assert asked.parts == d.parts

      refused =
        later(d, %{"move" => "refuse", "say" => "No dragons here.", "alternative" => "human"})

      assert refused.parts == d.parts
      assert {:gm, "No dragons here."} = List.last(refused.conversation.turns)
    end

    test "at the cap with the core set the talk is closed and the parts stay" do
      d = set_draft()

      d = %{
        d
        | conversation: %{d.conversation | player_turns: Conversation.max_player_turns() - 1}
      }

      d = later(d, CreationGmStub.accept())

      assert Conversation.closed?(d.conversation)
      assert Parts.ready?(d.parts) and Parts.value(d.parts, "name") == "Senn"
      assert Conversation.player_says(d.conversation, "one more") == {:error, :closed}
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
      assert_received {:answered, %Conversation{turns: turns, slip: slip}}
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
