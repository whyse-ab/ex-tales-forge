defmodule TalesForge.Characters.Creation.ConversationTest do
  # The scripted GM keeps its replies in :persistent_term, so not async.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias TalesForge.Characters.Creation.{Conversation, Edit, Parts, Turn}
  alias TalesForge.Characters.Creation.Conversation.{Prompt, StubAdapter}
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

    test "a 25th line is stored: there is no line cap" do
      c = Enum.reduce(1..24, Conversation.new("tin_valley"), &say!(&2, "line #{&1}"))
      assert c.player_turns == 24
      {:ok, c} = Conversation.player_says(c, "line 25")
      assert c.player_turns == 25
      assert {:player, "line 25"} = List.last(c.turns)
    end
  end

  describe "answer/2" do
    test "an ask adds the GM's question" do
      CreationGmStub.install([CreationGmStub.say("Which road?")])
      c = Conversation.new("tin_valley") |> say!("I am a miner.")
      answered = Conversation.answer(c, adapter: CreationGmStub, draft_id: "draft-1")

      assert List.last(answered.turns) == {:gm, "Which road?"}

      assert_received {:creation_gm_request,
                       %{draft_id: "draft-1", adventure_id: "tin_valley"} = request}

      assert {:player, "I am a miner."} in request.turns
    end

    test "a GM fill gives the proposal and keeps the talk open" do
      CreationGmStub.install([CreationGmStub.fill()])
      c = Conversation.new("tin_valley") |> say!("I am Senn, a miner.")
      {answered, proposal} = Conversation.reply(c, adapter: CreationGmStub)

      assert proposal.name == "Senn"
      assert List.last(answered.turns) == {:gm, "Then it is written."}
      assert proposal.paragraph =~ "Senn came off the west road"
      assert {:ok, _} = Conversation.player_says(answered, "I wear a green cloak.")
    end

    test "a rejected reply is tried once more, and each rejection is logged" do
      CreationGmStub.install([
        CreationGmStub.fill(%{"move" => "settle"}),
        CreationGmStub.say()
      ])

      c = Conversation.new("tin_valley") |> say!("Hello")

      log =
        capture_log(fn ->
          answered = Conversation.answer(c, adapter: CreationGmStub, draft_id: "d-9")
          assert List.last(answered.turns) == {:gm, "Where did you come from?"}
        end)

      assert log =~ "creation_gm rejected reason=unknown_key:move draft=d-9 try=1"
      refute log =~ "try=2"
    end

    test "two rejections give the fixed apology and the player's last line stays" do
      bad = [
        CreationGmStub.fill(%{"str" => 18}),
        %{"say" => "No.", "alternative" => "human"}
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
      assert log =~ "reason=unknown_key:alternative"
      assert {:player, "A dragon, please."} in answered.turns
      assert {:gm, "The thread slipped" <> _} = List.last(answered.turns)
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

    test "the stub asks once, then fills the name and story, never a people, class or origin" do
      c = Conversation.new("tin_valley") |> say!("I am Senn, a dwarf who was a miner.")
      {c, %{name: nil}} = Conversation.reply(c, adapter: StubAdapter)
      assert {:gm, "What name are you known by" <> _} = List.last(c.turns)

      {_c, proposal} = c |> say!("Off the west road.") |> Conversation.reply(adapter: StubAdapter)
      assert proposal.name == "Senn"
      assert proposal.paragraph =~ "Off the west road."
    end

    test "the stub gives the same reply for the same input" do
      c =
        Conversation.new("crossroads_ledger")
        |> say!("Hi")
        |> say!("An elf, a scholar. Call me Sela.")

      request = %{
        turns: c.turns,
        canon: TalesForge.World.Adventures.Canon.load("crossroads_ledger")
      }

      assert StubAdapter.propose(request) == StubAdapter.propose(request)

      assert {:ok, %{"name" => "Sela"} = reply} = StubAdapter.propose(request)
      refute Enum.any?(~w(people class origin), &Map.has_key?(reply, &1))
    end

    test "the stub asks for a name instead of filling the parts without one" do
      c = Conversation.new("tin_valley") |> say!("Hi") |> say!("An elf, a scholar.")
      request = %{turns: c.turns, canon: TalesForge.World.Adventures.Canon.load("tin_valley")}

      assert {:ok, %{"say" => "What name shall I write" <> _} = reply} =
               StubAdapter.propose(request)

      refute Map.has_key?(reply, "name")
    end
  end

  describe "the open talk after the core is set (parts, no agreement)" do
    defp set_draft(overrides \\ %{}) do
      CreationGmStub.install([CreationGmStub.fill(overrides)])

      {:ok, draft} =
        Turn.said(
          TalesForge.Characters.Creation.new("tin_valley"),
          "I am Senn, a human warrior, once a miner."
        )

      Turn.answer(draft, adapter: CreationGmStub)
    end

    defp later(draft, reply, line \\ "I wear a green cloak.") do
      CreationGmStub.install([reply])
      {:ok, draft} = Turn.said(draft, line)
      Turn.answer(draft, adapter: CreationGmStub)
    end

    test "a later GM fill folds new detail into the look, carry and paragraph parts" do
      d =
        set_draft()
        |> later(
          CreationGmStub.fill(%{
            "paragraph" => "Senn came off the west road in a green cloak.",
            "appearance" => "A green cloak, patched at the elbow.",
            "personality" => "Wary, with a dry humour."
          })
        )

      assert Parts.value(d.parts, "paragraph") =~ "green cloak"
      assert Parts.value(d.parts, "look") == "A green cloak, patched at the elbow."
      assert Parts.value(d.parts, "carry") == "Wary, with a dry humour."
      assert d.parts["look"].set_by == :gm
    end

    test "the request carries the parts, so the GM can fold each line in" do
      d = set_draft()
      assert Parts.value(d.parts, "name") == "Senn"
      _ = later(d, CreationGmStub.fill())

      assert_received {:creation_gm_request,
                       %{parts: %{"name" => %{value: "Senn"}, "people" => %{value: "human"}}} =
                         request}

      refute Map.has_key?(request, :agreed)
      refute Map.has_key?(request, :turns_left)
    end

    for key <- ~w(name paragraph) do
      test "a later GM fill with a null #{key} keeps the #{key} part" do
        d = set_draft()
        before = Parts.value(d.parts, unquote(key))
        assert before

        d =
          later(
            d,
            CreationGmStub.fill(%{unquote(key) => nil, "appearance" => "A green cloak."})
          )

        assert Parts.value(d.parts, unquote(key)) == before
        assert Parts.value(d.parts, "look") == "A green cloak."
      end
    end

    test "a reply with only the detail keeps every part" do
      d = set_draft()

      after_detail = later(d, %{"say" => "Noted.", "appearance" => "A green cloak."})

      assert Map.delete(after_detail.parts, "look") == d.parts
      assert {:gm, "Noted."} = List.last(after_detail.conversation.turns)
    end

    test "a reply on a line without the whole core is not refused: it writes what it holds" do
      CreationGmStub.install([CreationGmStub.fill()])
      {:ok, d} = Turn.said(TalesForge.Characters.Creation.new("tin_valley"), "I am Senn.")
      d = Turn.answer(d, adapter: CreationGmStub)

      assert {:gm, "Then it is written."} = List.last(d.conversation.turns)
      assert Parts.value(d.parts, "name") == "Senn" and Parts.value(d.parts, "people") == nil
      refute Parts.ready?(d.parts)
    end

    test "a words-only reply after the core is set leaves the parts as they were" do
      d = set_draft()

      asked = later(d, CreationGmStub.say("What colour is the cloak?"))
      assert asked.parts == d.parts
      assert {:gm, "What colour is the cloak?"} = List.last(asked.conversation.turns)
    end

    test "a GM fill never replaces a part the player set" do
      CreationGmStub.install([CreationGmStub.fill(%{"name" => "Brin"})])

      {:ok, d} =
        Turn.said(
          TalesForge.Characters.Creation.new("tin_valley"),
          "My name is Senn, an ex-miner."
        )

      d = Turn.answer(d, adapter: CreationGmStub)

      assert Parts.value(d.parts, "origin") == "miner"
      assert d.parts["origin"].set_by == :player
      assert %{value: "Senn", set_by: :player} = d.parts["name"]
    end

    test "a GM value the player replaced is declined: the GM never writes it again" do
      d = set_draft()
      assert d.parts["name"].set_by == :gm
      {:ok, d} = Edit.put(d, "name", "Brin")
      assert d.declined == %{"name" => ["Senn"]}

      {:ok, d} = Edit.put(d, "name", "")
      refute Map.has_key?(d.parts, "name")
      flush_requests()
      d = later(d, CreationGmStub.fill())
      assert Parts.value(d.parts, "name") == nil
      assert_received {:creation_gm_request, %{declined: %{"name" => ["Senn"]}} = request}

      assert Prompt.note(request) =~
               ~s{Declined by the player (never send these again): name "Senn".}

      d = later(d, CreationGmStub.fill(%{"name" => "Tam"}))
      assert %{value: "Tam", set_by: :gm} = d.parts["name"]
    end

    defp flush_requests do
      receive do
        {:creation_gm_request, _} -> flush_requests()
      after
        0 -> :ok
      end
    end

    test "a GM that changes its own value declines nothing" do
      d = later(set_draft(), CreationGmStub.fill(%{"name" => "Tam"}))
      assert Parts.value(d.parts, "name") == "Tam" and d.declined == %{}
    end
  end

  describe "a spend cap" do
    test "is not retried: the GM rests, the player's line stays, one call was made" do
      CreationGmStub.install([{:error, {:spend_cap, :draft}}, CreationGmStub.fill()])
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
      assert_received {:answered, %Conversation{turns: turns}}
      assert {:player, "Hello"} in turns
      assert {:gm, "The Game Master is resting" <> _} = List.last(turns)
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
