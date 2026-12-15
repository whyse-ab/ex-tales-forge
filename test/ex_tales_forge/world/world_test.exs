defmodule TalesForge.WorldTest do
  @moduledoc """
  WORLD_AGENTS=on prototype: persons and locations are processes that hold
  facts; the GM gets them in the per-turn section, prices come from code
  (`World.Prices`) and new facts and promises are read from the narration
  after the turn (`World.Extract`) and written back to the owning agent.
  Default off.
  """
  use TalesForge.DataCase, async: false

  doctest TalesForge.World.Prices

  import Ecto.Query

  alias TalesForge.AI.LLM
  alias TalesForge.AI.Prompt.Assemble
  alias TalesForge.AI.Prompt.Files
  alias TalesForge.Game.Actions.MechanicalResolution
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Context
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Turn
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions
  alias TalesForge.Ops.Config
  alias TalesForge.Schemas.AICall
  alias TalesForge.World
  alias TalesForge.World.{Entity, Extract, Prices}

  setup do
    on_exit(fn ->
      for k <- ~w(WORLD_AGENTS XAI_API_KEY), do: System.delete_env(k)
      Application.delete_env(:ex_tales_forge, :world_extract_mode)
      System.put_env("LLM_PROVIDER", "mock")
    end)

    {:ok, session} = Sessions.create_session(%{name: "World", adventure_id: "tin_valley"})
    %{session: session}
  end

  test "off by default; the GM schema has no new_facts (extraction replaced it)" do
    refute Config.world_agents?()
    System.put_env("WORLD_AGENTS", "on")
    assert World.enabled?()
    refute Map.has_key?(props(), "new_facts")
    refute inspect(LLM.narration_schema()) =~ ~r/max(Length|Items)/
    assert LLM.conv_id(tier: :fact_extract, session_id: "s1") == "s1:facts"
  end

  test "collect starts the location chain and the people present, in budget order", %{
    session: session
  } do
    agents = World.collect(session.id, session.world_state)

    assert Enum.map(agents, &{&1.id, &1.role}) == [
             {"valley_inn", :here},
             {"innkeep", :present},
             {"tin_valley_village", :around},
             {"tin_valley_region", :around}
           ]

    assert Enum.map(agents, & &1.name) ==
             ["Valley Inn", "Brenna Holt", "Tin Valley village", "Tin Valley"]

    assert is_pid(Entity.whereis(session.id, "valley_inn"))

    section = TalesForge.AI.Prompt.Sections.WorldFacts.text(agents)
    assert section =~ "## World facts (true in this world; keep to them)"
    assert section =~ "- Valley Inn [valley_inn] (here): Mug of ale: 2 copper;"
    assert section =~ "Private room: 3 silver a night, paid up front"
    assert section =~ "- Brenna Holt [innkeep] (present):"
    assert section =~ "orc nest"
    assert String.length(section) < 1_500
    assert TalesForge.AI.Prompt.Sections.WorldFacts.text([]) == nil
  end

  test "validate_facts checks new facts; stored ones reach the agents and survive a restart", %{
    session: session
  } do
    world = session.world_state
    agents = World.collect(session.id, world)

    new_facts = [
      %{
        "about" => "innkeep",
        "kind" => "promise",
        "text" => "Keep the back room for Lotta until dusk"
      },
      %{"about" => "[valley_inn]", "kind" => "price", "text" => "Stabling: 4 copper a night"},
      %{"about" => "valley_inn", "kind" => "price", "text" => "Room for the night: 2 silver"},
      %{"about" => "innkeep", "kind" => "price", "text" => "Stew: 2 copper"},
      %{"about" => "valley_inn", "kind" => "promise", "text" => "The inn promises nothing"},
      %{"about" => "harpy_roost", "kind" => "fact", "text" => "Harpies nest on the ridge"},
      %{
        "about" => "Brenna Holt",
        "kind" => "fact",
        "text" => "keep the back room for Lotta until dusk!"
      }
    ]

    {accepted, rejected} = World.validate_facts(agents, new_facts, 2)

    assert [
             {"innkeep", %{"kind" => "promise", "turn" => 2, "source" => "narration"}},
             {"valley_inn", %{"kind" => "price"}}
           ] =
             accepted

    assert Enum.map(rejected, &elem(&1, 1)) ==
             [:price_conflict, :price_conflict, :promise_not_person, :unknown_entity, :duplicate]

    :ok = World.store_facts(session.id, accepted, 2)

    assert %{"innkeep" => [%{"text" => "Keep the back room for Lotta until dusk"}]} =
             World.stored_facts(session.id)

    refute Repo.exists?(
             from e in SessionEvent,
               where: e.game_session_id == ^session.id and e.player_aware == true
           )

    # The running agent gets it ...
    :ok = World.commit(session.id, accepted, [%{"npc_id" => "innkeep", "emotion" => "wary"}])
    brenna = Entity.state(Entity.whereis(session.id, "innkeep"))
    assert Enum.any?(brenna.facts, &(&1["kind"] == "promise"))
    assert brenna.mood["emotion"] == "wary"

    # ... and a restarted agent rehydrates it from the stored events.
    GenServer.stop(Entity.whereis(session.id, "innkeep"))
    GenServer.stop(Entity.whereis(session.id, "valley_inn"))
    agents = World.collect(session.id, world)

    assert TalesForge.AI.Prompt.Sections.WorldFacts.text(agents) =~
             "promised: Keep the back room for Lotta until dusk (turn 2)"

    assert TalesForge.AI.Prompt.Sections.WorldFacts.text(agents) =~
             "Stabling: 4 copper a night (turn 2)"
  end

  describe "prices from code" do
    setup %{session: session} do
      %{agents: World.collect(session.id, session.world_state), world: session.world_state}
    end

    test "a question gets the listed price, nothing is charged", %{agents: agents, world: world} do
      {lines, 0} =
        Prices.resolve(agents, world, %Prices.Turn{
          raw_action: "Is there a room free, and a bowl of stew?"
        })

      assert lines == [
               "Price: Bowl of stew, 5 copper",
               "Price: Private room, one night, 3 silver"
             ] or
               lines == [
                 "Price: Private room, one night, 3 silver",
                 "Price: Bowl of stew, 5 copper"
               ]
    end

    test "handing over coins pays the listed price from the character's coins", %{
      agents: agents,
      world: world
    } do
      world = put_in(world, ["character", "coins"], %{"silver" => 1})

      {lines, paid} =
        Prices.resolve(agents, world, %Prices.Turn{
          raw_action: "I slide a silver coin over for the stew."
        })

      assert lines == ["Purchase: Bowl of stew, 5 copper, paid (server)"]
      assert paid == 5
    end

    test "paying is a statement; a question only asks" do
      assert Prices.payment?(
               "Ah, two copper it is for that fine ale. What troubles these folk?",
               nil
             )

      assert Prices.payment?("Three silver for the room; here's the coin.", nil)
      assert Prices.payment?("I slide two coppers over. Enough?", nil)
      refute Prices.payment?("Could I pay for a room tonight?", nil)
      refute Prices.payment?("Two copper? For that?", nil)
      refute Prices.payment?("Is there stew tonight?", nil)
      refute Prices.payment?("I'll take the room gladly. Does the stew cost extra?", nil)
    end

    test "paying an amount without naming the item pays for what costs that", %{
      agents: agents,
      world: world
    } do
      text = "I place five copper coins on the bar. Any news from the valley?"

      {lines, paid} =
        Prices.resolve(agents, world, %Prices.Turn{raw_action: text})

      assert lines == ["Purchase: Bowl of stew, 5 copper, paid (server)"]
      assert paid == 5

      assert Prices.amount("three silver and five copper") == 35

      text = "I count out three silver and five copper and slide them over, taking the bowl."

      {lines, _paid} =
        Prices.resolve(agents, world, %Prices.Turn{raw_action: text})

      assert Enum.sort(lines) == [
               "Purchase: Bowl of stew, 5 copper, paid (server)",
               "Purchase: Private room, one night, 3 silver, paid (server)"
             ]
    end

    test "paying buys what is named outside questions", %{agents: agents, world: world} do
      {lines, _paid} =
        Prices.resolve(agents, world, %Prices.Turn{
          raw_action: "I'll pay for the room. Is the stew any good?"
        })

      assert lines == ["Purchase: Private room, one night, 3 silver, paid (server)"]
    end

    test "the amount picks among the items named", %{agents: agents, world: world} do
      text = "Two copper it is for that fine ale. And aye, the stew sounds a blessing."

      {lines, _paid} =
        Prices.resolve(agents, world, %Prices.Turn{raw_action: text})

      assert lines == ["Purchase: Mug of ale, 2 copper, paid (server)"]
    end

    test "too little money is reported, not charged", %{agents: agents, world: world} do
      world = put_in(world, ["character", "coins"], %{"copper" => 3})

      {lines, 0} =
        Prices.resolve(agents, world, %Prices.Turn{
          raw_action: "I pay for a room for the night."
        })

      assert lines == ["Purchase: Private room, one night, 3 silver, not paid (has 3 copper)"]
    end

    test "nothing mentioned, no lines; money words", %{agents: agents, world: world} do
      assert {[], 0} =
               Prices.resolve(agents, world, %Prices.Turn{
                 raw_action: "I look around the common room."
               })

      assert TalesForge.AI.Prompt.Sections.Prices.text([]) == nil
      assert Prices.money(30) == "3 silver"
      assert Prices.money(535) == "1 gold 3 silver 5 copper"
    end
  end

  test "extraction builds a small prompt from the turn's agents", %{session: session} do
    agents = World.collect(session.id, session.world_state)
    user = Extract.user(agents, "I ask about the orcs", "Brenna frowns.")
    assert user =~ "- innkeep: Brenna Holt (person, present)"
    assert user =~ "valley_inn: Mug of ale: 2 copper"
    assert user =~ "GM narration this turn:\nBrenna frowns."
    assert Extract.system() =~ ~s("about" must be one of the ids)
  end

  test "facts are a per-turn section; the cached prefix is unchanged", %{session: session} do
    agents = World.collect(session.id, session.world_state)
    context = Context.build_gm_context(session)
    {action, handler} = action(context, "ask Brenna for a room")
    mech = %MechanicalResolution{}

    turn = %Files.GmTurn{
      mechanical: mech,
      player_action: action,
      handler: handler,
      turn_number: 2
    }

    plain = Assemble.gm_messages(context, turn)

    with_facts =
      Assemble.gm_messages(Map.put(context, :world_facts, agents), turn,
        flags: %{world_agents: true}
      )

    assert Enum.take(with_facts, 4) == Enum.take(plain, 4)
    assert List.last(with_facts).content =~ "## World facts"
    refute List.last(plain).content =~ "## World facts"
  end

  test "a turn with the flag on prices in code, then extracts facts from the narration", %{
    session: session
  } do
    System.put_env("WORLD_AGENTS", "on")
    System.put_env("LLM_PROVIDER", "xai")
    System.put_env("XAI_API_KEY", "test-key")
    Application.put_env(:ex_tales_forge, :world_extract_mode, :sync)
    test_pid = self()

    gm = Jason.encode!(%{"narrative" => "Brenna nods. \"Back room's yours till dusk.\""})

    facts =
      Jason.encode!(%{
        "facts" => [
          %{"about" => "innkeep", "kind" => "promise", "text" => "Hold the back room until dusk"}
        ]
      })

    Req.Test.stub(TalesForge.AI.LLM, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      [conv] = Plug.Conn.get_req_header(conn, "x-grok-conv-id")
      body = Jason.decode!(body)
      send(test_pid, {:llm, conv, body})
      content = if String.ends_with?(conv, ":facts"), do: facts, else: gm

      Req.Test.json(conn, %{
        "choices" => [%{"message" => %{"role" => "assistant", "content" => content}}],
        "usage" => %{"prompt_tokens" => 100, "completion_tokens" => 10}
      })
    end)

    text = "Is the back room free tonight?"
    {action, _} = action(Context.build_gm_context(session), text)

    assert {:ok, _} = Turn.run(session.id, {text, PlayerAction.encode(action)})

    session_id = session.id
    assert_receive {:llm, ^session_id, body}
    last = List.last(body["messages"])["content"]
    assert last =~ "Private room: 3 silver a night"
    assert last =~ "## Prices this turn"
    assert last =~ "Price: Private room, one night, 3 silver"
    refute body["response_format"]["json_schema"]["schema"]["properties"]["new_facts"]

    facts_conv = session.id <> ":facts"
    assert_receive {:llm, ^facts_conv, extract}
    assert List.last(extract["messages"])["content"] =~ "Back room's yours till dusk."

    assert %{"innkeep" => [%{"kind" => "promise", "text" => "Hold the back room until dusk"}]} =
             World.stored_facts(session.id)

    # The extract job carries the turn number, and the stored event keeps it.
    assert [1] =
             Repo.all(
               from e in SessionEvent,
                 where: e.game_session_id == ^session.id and e.kind == "world_fact",
                 select: e.turn_number
             )

    calls =
      Repo.all(
        from c in AICall,
          where: c.game_session_id == ^session.id,
          select: {c.call_type, c.purpose}
      )

    assert {"llm", "fact_extract"} in calls
    assert {"function", "turn.world_facts"} in calls
    assert {"function", "turn.prices"} in calls
    assert {"function", "turn.world_writeback"} in calls
  end

  defp props, do: Map.new(prop_list())
  defp prop_list, do: LLM.narration_schema()["properties"].values

  # #921 (#924 review): a world price paid is booked straight on the fact
  # chronicle as a spend fact, and the purse on the chronicle goes down by it.
  test "a world price paid leaves a spend fact on the chronicle", %{session: session} do
    System.put_env("WORLD_AGENTS", "on")
    id = session.id
    me = TalesForge.Game.Chronicle.Cast.player(id)
    chronicle = TalesForge.Game.Chronicle
    before = chronicle.purse(chronicle.load(id), me)

    text = "I pay five copper for the stew."
    {action, _} = action(Context.build_gm_context(session), text)
    assert {:ok, _} = Turn.run(id, {text, PlayerAction.encode(action)})

    rows = chronicle.load(id)

    assert [%{"copper" => 5, "why" => "a price"}] =
             TalesForge.Game.Chronicle.Facts.facts(rows, "spend")

    assert chronicle.purse(rows, me) == before - 5

    assert TalesForge.World.Coins.coin_total_copper(
             Sessions.get_session!(id).world_state["character"]["coins"]
           ) == before - 5
  end

  defp action(context, text) do
    action =
      text
      |> Intent.heuristic_intent(context.intent_context)
      |> Intent.validate_player_action(context.intent_context)

    {action, TalesForge.Game.Rules.Actions.resolve(action)}
  end
end
