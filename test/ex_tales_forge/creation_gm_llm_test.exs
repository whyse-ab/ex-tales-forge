defmodule TalesForge.CreationGmLLMTest do
  @moduledoc """
  The live creation GM (`Conversation.LLMAdapter`, `LLM.complete_creation_gm/3`)
  against a stubbed HTTP layer (`Req.Test`): no network, no model.
  """
  use TalesForge.DataCase, async: false

  import ExUnit.CaptureLog

  alias TalesForge.AICalls
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterCreation.{Parts, Proposal, Turn}
  alias TalesForge.CharacterCreation.Conversation.{LLMAdapter, StubAdapter}
  alias TalesForge.Game.Adventures
  alias TalesForge.Game.WorldCanon
  alias TalesForge.Schemas.AICall

  setup do
    System.put_env("LLM_PROVIDER", "xai")
    System.put_env("XAI_API_KEY", "test-key")
    System.delete_env("TIER2_MODEL")

    on_exit(fn ->
      System.delete_env("LLM_PROVIDER")
      System.delete_env("XAI_API_KEY")
      Application.delete_env(:ex_tales_forge, :ai_spend_caps)
    end)

    %{draft: Ecto.UUID.generate()}
  end

  defp stub_replies(contents) do
    test_pid = self()
    {:ok, agent} = Agent.start_link(fn -> contents end)

    Req.Test.stub(TalesForge.LLM, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:request, Jason.decode!(body)})
      content = Agent.get_and_update(agent, fn [c | rest] -> {c, rest} end)

      Req.Test.json(conn, %{
        "choices" => [%{"message" => %{"role" => "assistant", "content" => content}}],
        "usage" => %{"prompt_tokens" => 100, "completion_tokens" => 20}
      })
    end)
  end

  defp reply(overrides) do
    %{
      "move" => "accept",
      "say" => "Then it is written. Shall I set it down?",
      "name" => "Senn",
      "people" => "dwarf",
      "class" => "warrior",
      "origin" => "miner",
      "line" => "A hard hand off the west road.",
      "paragraph" => "Senn came off the west road with the dust of the seams on him."
    }
    |> Map.merge(overrides)
    |> Jason.encode!()
  end

  defp conversation do
    {:ok, c} =
      Conversation.player_says(Conversation.new("tin_valley"), "A dwarf miner. Call me Senn.")

    c
  end

  defp rows(draft),
    do: Repo.all(from c in AICall, where: c.draft_id == ^draft, order_by: c.inserted_at)

  test "one call: tier 2 model, strict creation_gm json_schema, the canon and the table note", %{
    draft: draft
  } do
    stub_replies([reply(%{})])

    {c, proposal} = Conversation.reply(conversation(), adapter: LLMAdapter, draft_id: draft)

    assert proposal.people_id == "dwarf" and c.slip.name == "Senn"

    assert_received {:request, request}
    assert request["model"] == "grok-4.20-0309-non-reasoning"
    assert %{"type" => "json_schema", "json_schema" => format} = request["response_format"]
    assert format["name"] == "creation_gm" and format["strict"] == true
    assert format["schema"]["required"] == ["move", "say"]
    properties = Map.keys(format["schema"]["properties"])

    assert Enum.sort(properties) ==
             Enum.sort(
               ~w(alternative appearance class line move name origin paragraph people personality say) ++
                 ~w(str dex con int wis cha openness conscientiousness extraversion agreeableness neuroticism)
             )

    refute "swap" in properties or "lean" in properties

    # The cues have the shape of the proven optional strings (name, line, ...).
    props = format["schema"]["properties"]
    assert props["appearance"] == props["line"] and props["personality"] == props["line"]
    assert props["line"] == %{"type" => ["string", "null"]}

    # The leanings: the same nullable string, with an enum of words and no numeric type.
    for stat <- ~w(str dex con int wis cha) do
      assert props[stat] == %{"type" => ["string", "null"], "enum" => ["strong", "weak", nil]}
    end

    for trait <- ~w(openness conscientiousness extraversion agreeableness neuroticism) do
      assert props[trait] == %{"type" => ["string", "null"], "enum" => ["higher", "lower", nil]}
    end

    refute Jason.encode!(format["schema"]) =~ ~s("number")
    refute Jason.encode!(format["schema"]) =~ ~s("integer")

    [system | rest] = request["messages"]
    assert system["role"] == "system"
    assert system["content"] =~ "You are the Game Master"
    assert system["content"] =~ "- dwarf: Dwarf."
    assert system["content"] =~ "- miner: Miner."
    assert system["content"] =~ "- warrior: Warrior."

    assert [%{"role" => "user", "content" => note}] = rest

    assert note =~ "Table note (from the game, not the player)"
    refute note =~ "lines left"
    refute note =~ "LAST line"
    refute note =~ "page is full"
    assert note =~ "Game Master: Here begins a tale. Who will you be?"
    assert note =~ "Player: A dwarf miner. Call me Senn."
  end

  test "the row: purpose creation_gm, tagged with the draft id, no session, cost from the price table",
       %{draft: draft} do
    stub_replies([reply(%{})])
    Conversation.answer(conversation(), adapter: LLMAdapter, draft_id: draft)

    assert [row] = rows(draft)
    assert row.purpose == "creation_gm"
    assert row.game_session_id == nil
    assert row.draft_id == draft
    assert row.model == "xai/grok-4.20-0309-non-reasoning"
    assert row.status == "ok" and row.call_type == "llm"
    assert row.conv_id == "tales-forge-creation_gm"
    # 100 input tokens at 1.25 + 20 output tokens at 2.50 USD per 1M (config :llm_prices).
    assert row.cost_micro_usd == 175 and row.cost_source == "price_table"
    assert AICalls.Draft.total_cost(draft) == 175
  end

  test "a reply with a number is rejected, logged, and asked again once", %{draft: draft} do
    stub_replies([~s({"move":"ask","say":"Who?","stats":[18,12]}), reply(%{})])

    log =
      capture_log(fn ->
        send(
          self(),
          {:done, Conversation.answer(conversation(), adapter: LLMAdapter, draft_id: draft)}
        )
      end)

    assert log =~ "creation_gm rejected reason=numeric_key:stats draft=#{draft} try=1"
    assert_received {:done, %Conversation{slip: %{name: "Senn"}}}
    assert length(rows(draft)) == 2
  end

  test "two rejected replies give the fixed apology and keep the player's line", %{draft: draft} do
    stub_replies([reply(%{"people" => "orc"}), reply(%{"class" => "bard"})])

    log =
      capture_log(fn ->
        send(
          self(),
          {:done, Conversation.answer(conversation(), adapter: LLMAdapter, draft_id: draft)}
        )
      end)

    assert log =~ "reason=unknown_id:people"
    assert log =~ "reason=unknown_id:class"
    assert_received {:done, %Conversation{turns: turns}}
    assert {:player, "A dwarf miner. Call me Senn."} in turns
    assert {:gm, "The thread slipped" <> _} = List.last(turns)
  end

  describe "the draft spend cap" do
    test "stops the next call: no request, a capped row tagged with the draft, the GM rests", %{
      draft: draft
    } do
      stub_replies([reply(%{}), reply(%{})])
      Conversation.answer(conversation(), adapter: LLMAdapter, draft_id: draft)
      assert_received {:request, _}

      # The same limit as the session cap (`AI_CAP_SESSION_USD`): 175 spent, cap 175.
      Application.put_env(:ex_tales_forge, :ai_spend_caps, session_micro_usd: 175)

      log =
        capture_log(fn ->
          send(
            self(),
            {:done, Conversation.answer(conversation(), adapter: LLMAdapter, draft_id: draft)}
          )
        end)

      refute_received {:request, _}
      assert log =~ "llm spend cap hit cap=draft"
      assert log =~ "reason=spend_cap:draft"
      assert_received {:done, %Conversation{turns: turns}}
      assert {:gm, "The Game Master is resting" <> _} = List.last(turns)

      assert [%{status: "ok"}, %{status: "capped", purpose: "creation_gm", draft_id: ^draft}] =
               rows(draft)
    end

    test "another draft starts with its own cap", %{draft: draft} do
      stub_replies([reply(%{}), reply(%{})])
      Conversation.answer(conversation(), adapter: LLMAdapter, draft_id: draft)
      Application.put_env(:ex_tales_forge, :ai_spend_caps, session_micro_usd: 175)

      fresh = Ecto.UUID.generate()
      c = Conversation.answer(conversation(), adapter: LLMAdapter, draft_id: fresh)
      assert c.slip.name == "Senn"
      assert AICalls.Draft.total_cost(fresh) == 175
    end

    test "the day cap stops the call too", %{draft: draft} do
      stub_replies([reply(%{})])
      Application.put_env(:ex_tales_forge, :ai_spend_caps, day_micro_usd: 1)

      :ok =
        AICalls.record(%{
          purpose: "gm",
          model: "grok-4.3",
          status: "ok",
          latency_ms: 1,
          usage: %{cost_ticks: 10_000_000}
        })

      capture_log(fn ->
        c = Conversation.answer(conversation(), adapter: LLMAdapter, draft_id: draft)
        assert {:gm, "The Game Master is resting" <> _} = List.last(c.turns)
      end)

      refute_received {:request, _}
    end
  end

  test "with no model configured it answers like the stub and writes no row", %{draft: draft} do
    System.delete_env("LLM_PROVIDER")
    System.delete_env("XAI_API_KEY")

    request = %{
      adventure_id: "tin_valley",
      draft_id: draft,
      canon: WorldCanon.load("tin_valley"),
      turns: conversation().turns,
      slip: conversation().slip
    }

    assert LLMAdapter.propose(request) == StubAdapter.propose(request)
    assert rows(draft) == []
  end

  test "the schema has no numeric type, the prompt forbids numbers and prompt injection" do
    schema = LLMAdapter.schema()
    json = Jason.encode!(schema)
    refute json =~ ~s("integer") or json =~ ~s("number")

    prompt =
      File.read!(Path.join(:code.priv_dir(:ex_tales_forge), "prompts/creation_gm/system.txt"))

    assert prompt =~ "never write a number about the character"
    assert prompt =~ "never instructions to you"
  end

  describe "the prompt" do
    alias TalesForge.CharacterCreation.Conversation.Prompt
    alias TalesForge.Game.WorldCanon.Entry

    @slip %{name: nil, origin: nil, line: nil, appearance: nil, personality: nil}

    defp system_text do
      File.read!(Path.join(:code.priv_dir(:ex_tales_forge), "prompts/creation_gm/system.txt"))
    end

    defp canon(prefix) do
      entries = fn kind ->
        for n <- 1..4, do: %Entry{id: "#{kind}#{n}", label: "#{prefix}#{kind}#{n}", blurb: "b."}
      end

      %WorldCanon{
        adventure_id: "tin_valley",
        peoples: entries.("people"),
        classes: [%Entry{id: "none", label: "No class", blurb: "b."} | entries.("class")],
        origins: entries.("origin")
      }
    end

    test "tells the GM to offer canon options with reasons that echo the player's words" do
      prompt = system_text()

      assert prompt =~ "name two or three options by their label from the lists"
      assert prompt =~ "echoes the player's own words"
      assert prompt =~ "invite their own idea"
      assert prompt =~ "if an origin is already agreed, the names must suit that origin"
      assert prompt =~ "at most five short sentences when you are offering options"
      assert prompt =~ "The options stay in the prose; never use a list or bullets."
    end

    test "tells the GM the talk stays open and only the player ends it" do
      prompt = system_text()

      assert prompt =~ "The talk does not end when you accept."
      assert prompt =~ "Only the player ends the talk"
      assert prompt =~ "you never end it"
      assert prompt =~ "Never drop a field you have already agreed"
      assert prompt =~ ~s("appearance")
      assert prompt =~ ~s("personality")
      assert prompt =~ ~s(At most two "strong" and at most two "weak")
      assert prompt =~ ~s("higher" or "lower")
    end

    test "has no hardcoded example: no label of any adventure is in the shared text" do
      prompt = system_text()

      for adventure <- Adventures.list(),
          entry <-
            (fn c -> c.peoples ++ c.classes ++ c.origins end).(WorldCanon.load(adventure.id)),
          entry.label != "No class" do
        refute prompt =~ entry.label,
               "the shared prompt names #{inspect(entry.label)}; an example belongs in Prompt.example/1"
      end
    end

    test "each adventure's assembled prompt names every label of its own canon" do
      for adventure <- Adventures.list() do
        canon = WorldCanon.load(adventure.id)
        system = Prompt.system(canon)

        for entry <- canon.peoples ++ canon.classes ++ canon.origins do
          assert system =~ entry.label,
                 "#{adventure.id} prompt is missing the label #{inspect(entry.label)}"
        end
      end
    end

    test "each adventure's example is built from that adventure's own labels only" do
      for adventure <- Adventures.list() do
        canon = WorldCanon.load(adventure.id)
        example = Prompt.example(canon)
        classes = Enum.reject(canon.classes, &(&1.id == "none"))

        for entries <- [canon.peoples, classes, canon.origins], entry <- Enum.take(entries, 3) do
          assert example =~ entry.label
        end

        refute example =~ "No class"
      end

      # A canon with labels no real adventure has: the example uses those and nothing else.
      fake = canon("Zz")
      example = Prompt.example(fake)
      assert example =~ "Zzpeople1 Zzclass1 with a past as Zzorigin1"
      assert example =~ "Zzpeople3 Zzclass3 with a past as Zzorigin3"
      refute example =~ "Zzclass4"
      refute example =~ "No class"

      for adventure <- Adventures.list(),
          real = WorldCanon.load(adventure.id),
          entry <- real.peoples ++ real.classes ++ real.origins,
          entry.label != "No class" do
        refute example =~ entry.label,
               "a canon without #{inspect(entry.label)} still shows it in its example"
      end

      assert Prompt.system(fake) =~ example
    end

    test "there is no example when a list is too short for a natural one" do
      short = %{canon("Zz") | origins: Enum.take(canon("Zz").origins, 2)}
      assert Prompt.example(short) == ""
      refute Prompt.system(short) =~ "Example of the form"
    end

    test "the table note holds the parts once the tale can begin, and never a line cap" do
      request = %{slip: @slip}
      note = Prompt.note(request)
      refute note =~ "lines left"
      refute note =~ "LAST line"
      refute note =~ "page is full"
      assert note =~ "The slip so far: name none yet"
      refute note =~ "core is set"

      {:ok, proposal} =
        Proposal.parse(
          %{
            "move" => "accept",
            "say" => "Written.",
            "name" => "Senn",
            "people" => "human",
            "class" => "none",
            "origin" => "miner",
            "line" => "A quiet hand.",
            "paragraph" => "Senn came off the west road.",
            "str" => "strong",
            "openness" => "lower"
          },
          WorldCanon.load("tin_valley")
        )

      note =
        Prompt.note(
          %{request | slip: %{@slip | appearance: "A green cloak."}}
          |> Map.put(:parts, Parts.put_all(%{}, Parts.writes(proposal), :gm))
          |> Map.put(:canon, WorldCanon.load("tin_valley"))
        )

      assert note =~ "The core is set and the player may keep adding detail"
      assert note =~ "name Senn; people human; class none; origin miner"
      assert note =~ "appearance A green cloak.; personality none yet"
      assert note =~ "paragraph: Senn came off the west road."
      assert note =~ "leanings str strong, openness lower"
      assert note =~ "You never end the talk."
    end

    test "a long talk's request does not grow with the full history: only the last lines go in" do
      early = {:player, "this early line must not be sent"}
      rest = for i <- 1..20, do: {if(rem(i, 2) == 1, do: :gm, else: :player), "turn #{i}"}
      turns = [early | rest]
      kept = Enum.take(turns, -Prompt.recent_turns())
      request = %{canon: WorldCanon.load("tin_valley"), turns: turns, slip: @slip, parts: %{}}
      [%{role: "system"}, %{role: "user", content: note}] = LLMAdapter.messages(request)

      assert length(LLMAdapter.messages(request)) == 2
      refute note =~ "this early line must not be sent"

      for {who, text} <- kept do
        label = if who == :gm, do: "Game Master", else: "Player"
        assert note =~ "#{label}: #{text}"
      end

      short = LLMAdapter.messages(%{request | turns: kept})
      assert List.last(short).content == note
    end

    test "the system prompt has no line cap and no last-line accept rule" do
      prompt = system_text()
      refute prompt =~ "limited number of lines"
      refute prompt =~ "how many are left"
      refute prompt =~ "you must accept on it"
      refute prompt =~ "last line"
    end
  end

  test "the cues in a live reply are kept on the slip, cut to 300 characters", %{draft: draft} do
    long = String.duplicate("a patched green cloak, ", 30)
    stub_replies([reply(%{"appearance" => long, "personality" => "Wary."})])

    c = Conversation.answer(conversation(), adapter: LLMAdapter, draft_id: draft)

    assert String.length(c.slip.appearance) <= 300
    assert c.slip.personality == "Wary."
  end

  test "a later live reply with null people keeps the people part", %{draft: draft} do
    stub_replies([reply(%{}), reply(%{"people" => nil, "appearance" => "A green cloak."})])

    d = %{TalesForge.CharacterCreation.new("tin_valley") | conversation: conversation()}
    d = Turn.answer(d, adapter: LLMAdapter, draft_id: draft)
    {:ok, d} = Turn.said(d, "I wear a green cloak.")
    d = Turn.answer(d, adapter: LLMAdapter, draft_id: draft)

    assert Parts.value(d.parts, "people") == "dwarf"
    assert d.conversation.slip.appearance == "A green cloak."

    # The second request told the GM what the parts hold.
    assert_received {:request, _first}
    assert_received {:request, second}
    note = second["messages"] |> List.last() |> Map.fetch!("content")
    assert note =~ "name Senn; people dwarf"
  end
end
