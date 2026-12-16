defmodule TalesForge.Game.Chronicle.LiveTest do
  # Issue #920: trade, inventory and purse on the live path, through the fact
  # chronicle, with Jev and the LLM stubbed (TalesForge.Game.Chronicle.TalkStub).
  use TalesForge.DataCase, async: false

  import Ecto.Query

  alias TalesForge.Game
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Checks.StateFacts
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions
  alias TalesForge.TurnPipeline.Replay

  # The player and Brenna at the inn. Brenna has 3 stew in stock and a price
  # for bread, but no bread. The player carries 2 knives. An axe lies here.
  defp world(me) do
    [
      %{"fact" => "thing", "id" => me, "name" => "Me", "kind" => "person"},
      %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
      %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item"},
      %{"fact" => "thing", "id" => "stew", "name" => "stew", "kind" => "item"},
      %{"fact" => "thing", "id" => "bread", "name" => "bread", "kind" => "item"},
      %{
        "fact" => "thing",
        "id" => "knife",
        "name" => "knife",
        "kind" => "item",
        "copper_value" => 4
      },
      %{"fact" => "at", "thing" => me, "place" => "inn"},
      %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
      %{"fact" => "at", "thing" => "axe", "place" => "ground", "in" => "inn"},
      %{"fact" => "at", "thing" => "stew", "place" => "brenna", "quantity" => 3},
      %{"fact" => "at", "thing" => "bread", "place" => "gone"},
      %{"fact" => "at", "thing" => "knife", "place" => me, "quantity" => 2},
      %{"fact" => "purse", "who" => me, "copper" => 10},
      %{"fact" => "purse", "who" => "brenna", "copper" => 20},
      %{"fact" => "price", "seller" => "brenna", "item" => "stew", "copper" => 5},
      %{"fact" => "price", "seller" => "brenna", "item" => "bread", "copper" => 2}
    ]
  end

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Live chronicle"})
    me = Chronicle.Cast.player(session.id)
    TalesForge.DataCase.clear_chronicle!(session.id)
    Chronicle.run(session.id, {:seed, world(me)})

    Application.put_env(:ex_tales_forge, :chronicle_talk_pid, self())

    on_exit(fn ->
      for key <- [:chronicle_talk_pid, :chronicle_talk_reads, :chronicle_talk_lines],
          do: Application.delete_env(:ex_tales_forge, key)
    end)

    %{id: session.id, me: me}
  end

  defp reads(map), do: Application.put_env(:ex_tales_forge, :chronicle_talk_reads, map)
  defp lines(lines), do: Application.put_env(:ex_tales_forge, :chronicle_talk_lines, lines)
  defp rows(id), do: Chronicle.load(id)

  defp held(id, who),
    do: Enum.sort(for(s <- Chronicle.inventory(rows(id), who), do: {s.id, s.quantity}))

  defp purse(id, who), do: Chronicle.purse(rows(id), who)
  defp tick(id), do: Chronicle.tick(rows(id))
  defp say(id, text), do: Sessions.submit_message(id, text)

  defp refusals(id),
    do: for(%{kind: "chronicle.refusal"} = row <- rows(id), do: row.payload["reason"])

  describe "buy" do
    test "/buy stew from brenna books the facts, moves the coins and uses one tick",
         %{id: id, me: me} do
      said = Game.slash_command(id, me, "/buy stew from brenna")
      assert {:ok, "You buy the stew from Brenna for 5 copper."} = said.outcome
      assert [_ | _] = said.facts
      assert Enum.all?(said.facts, &(&1.kind == "chronicle.fact"))
      assert held(id, me) == [{"knife", 2}, {"stew", 1}]
      assert held(id, "brenna") == [{"stew", 2}]
      assert purse(id, me) == 5
      assert purse(id, "brenna") == 25
      assert tick(id) == 1
    end

    test "the same buy as free text plays on the chronicle, not as a turn", %{id: id, me: me} do
      reads(%{"I buy a stew from Brenna." => "/buy stew from brenna"})

      assert {:ok, %{status: :chronicle, said: said}} = say(id, "I buy a stew from Brenna.")
      assert_received {:jev_read, "I buy a stew from Brenna.", _commands}
      assert said.command == "/buy stew from brenna"
      assert held(id, me) == [{"knife", 2}, {"stew", 1}]
      assert purse(id, me) == 5
      assert tick(id) == 1
      assert Repo.aggregate(TalesForge.Game.Schemas.Turn, :count) == 0
    end

    test "a buy with no stock is refused, moves nothing and uses no tick", %{id: id, me: me} do
      assert {:ok, %{status: :chronicle, said: said}} = say(id, "/buy bread from brenna")
      assert {:refused, _} = said.outcome
      assert refusals(id) == ["Brenna has no bread"]
      assert purse(id, me) == 10
      assert held(id, me) == [{"knife", 2}]
      assert tick(id) == 0
    end

    test "a buy with too little coin is refused, moves nothing and uses no tick",
         %{id: id, me: me} do
      Chronicle.run(id, {:seed, [%{"fact" => "purse", "who" => me, "copper" => 3}]})
      assert {:ok, %{said: %{outcome: {:refused, _}}}} = say(id, "/buy stew from brenna")
      assert refusals(id) == ["you have too little coin"]
      assert purse(id, me) == 3
      assert held(id, "brenna") == [{"stew", 3}]
      assert tick(id) == 0
    end
  end

  test "/pick up moves a ground item into the inventory", %{id: id, me: me} do
    assert {:ok, %{said: %{outcome: {:ok, _}}}} = say(id, "/pick up axe")
    assert held(id, me) == [{"axe", 1}, {"knife", 2}]
  end

  describe "a known verb with a missing argument" do
    test "/sell gives the player an in-character question, books nothing and starts no turn",
         %{id: id, me: me} do
      lines(["Sell what, friend?"])

      assert {:ok, %{status: :chronicle, said: said}} = say(id, "/sell")
      assert {:clarify, %{verb: "sell", argument: :item, problem: :missing}} = said.outcome
      assert said.command == "/sell"
      assert said.prose == "Sell what, friend?"
      assert said.facts == []

      # The LLM gets the player's words, the help of the verb and the missing argument.
      assert_received {:llm_speak, _system, prompt}
      assert prompt =~ "The player wrote: /sell"
      assert prompt =~ "Sell an item you carry"
      assert prompt =~ "item"

      assert refusals(id) == []
      assert tick(id) == 0
      assert purse(id, me) == 10
      assert Repo.aggregate(TalesForge.Game.Schemas.Turn, :count) == 0
    end

    test "/ask brenna asks for the hook and does not start the ask turn", %{id: id} do
      assert {:ok, %{status: :chronicle, said: said}} = say(id, "/ask brenna")
      assert {:clarify, %{verb: "ask", argument: :hook, problem: :missing}} = said.outcome
      assert refusals(id) == []
      assert Repo.aggregate(TalesForge.Game.Schemas.Turn, :count) == 0
    end

    test "an unknown verb is still the refusal unknown command", %{id: id} do
      assert {:ok, %{said: %{outcome: {:refused, _}}}} = say(id, "/dance")
      assert refusals(id) == ["unknown command"]
    end
  end

  test "a live session that starts normally has a seeded chronicle with real verbs" do
    {:ok, session} = Sessions.create_session(%{name: "Fresh chronicle"})
    me = Chronicle.Cast.player(session.id)
    verbs = for(%{verb: verb} <- Chronicle.run(session.id, {:allowed, me}), do: verb)
    assert "/look" in verbs
    assert "/drop" in verbs
    assert Chronicle.inventory(rows(session.id), me) != []
  end

  test "the play sheet, StateFacts and the premise check show the chronicle's goods after a trade",
       %{id: id} do
    say(id, "/buy stew from brenna")

    character = Sessions.get_session!(id).world_state["character"]

    assert %{"id" => "stew", "quantity" => 1} =
             Enum.find(character["inventory"], &(&1["id"] == "stew"))

    assert TalesForge.World.Coins.coin_total_copper(character["coins"]) == 5

    facts = StateFacts.build(character)
    assert StateFacts.fact(facts, :pack) =~ "stew"
    assert StateFacts.fact(facts, :coins) =~ "5"

    world = Sessions.get_session!(id).world_state
    state = PremiseCheck.state(%PremiseCheck.Input{world_before: world, world_after: world})
    assert state |> inspect() =~ "stew"
  end

  test "an NPC offer of stock it does not have moves nothing", %{id: id, me: me} do
    lines(["Fresh bread, two copper.", "Fresh bread, two copper."])
    reads(%{"Fresh bread, two copper." => "/offer bread"})
    before = rows(id)

    assert %{line: nil, outcome: {:refused, _}, facts: facts} =
             Talk.Npc.offer({id, Chronicle.load(id)}, "brenna", me)

    assert for(%{kind: "chronicle.refusal"} = row <- facts, do: row.payload["reason"]) ==
             ["Brenna has no bread", "Brenna has no bread"]

    assert refusals(id) == []
    assert Chronicle.open_offer(rows(id), me) == nil
    assert Enum.filter(rows(id), &(&1.kind == "chronicle.fact")) == before
  end

  test "changing the narration text changes no fact", %{id: id, me: me} do
    lines(["The stew steams."])
    say(id, "/buy stew from brenna")
    first = for row <- rows(id), do: Map.take(row, [:kind, :tick, :payload])

    {:ok, other} = Sessions.create_session(%{name: "Live chronicle 2"})
    TalesForge.DataCase.clear_chronicle!(other.id)
    Chronicle.run(other.id, {:seed, world(me)})
    lines(["A dragon eats the inn and pays you a hundred gold."])
    Game.slash_command(other.id, me, "/buy stew from brenna")
    second = for row <- rows(other.id), do: Map.take(row, [:kind, :tick, :payload])

    assert first == second
  end

  describe "sell, drop, give and spend" do
    test "as slash commands", %{id: id, me: me} do
      assert {:ok, %{said: %{outcome: {:ok, _}}}} = say(id, "/sell 1 knife to brenna")
      assert {:ok, %{said: %{outcome: {:ok, _}}}} = say(id, "/drop knife")
      assert held(id, me) == []
      assert Facts.quantity(rows(id), "knife", {:ground, "inn"}) == 1
      assert {:ok, %{said: %{outcome: {:ok, _}}}} = say(id, "/give 3 copper to brenna")
      assert purse(id, me) == 10 + 4 - 3
      assert held(id, "brenna") == [{"knife", 1}, {"stew", 3}]
    end

    test "as free text", %{id: id, me: me} do
      # Jev picks one of the allowed commands, so "a knife" sells the stack:
      # the allowed /sell names no number.
      reads(%{
        "I sell my knives to Brenna." => "/sell knife to brenna",
        "I pick up the axe." => "/pick up axe",
        "I give Brenna the axe." => "/give axe to brenna",
        "I buy a stew." => "/buy stew from brenna",
        "I drop the stew." => "/drop stew"
      })

      for text <- [
            "I sell my knives to Brenna.",
            "I pick up the axe.",
            "I give Brenna the axe.",
            "I buy a stew.",
            "I drop the stew."
          ] do
        assert {:ok, %{status: :chronicle, said: %{outcome: {:ok, _}}}} = say(id, text)
      end

      assert held(id, me) == []
      assert held(id, "brenna") == [{"axe", 1}, {"knife", 2}, {"stew", 2}]
      assert purse(id, me) == 10 + 8 - 5
      assert Facts.quantity(rows(id), "stew", {:ground, "inn"}) == 1
    end

    test "the engine books a spend on the chronicle", %{id: id, me: me} do
      assert {:ok, _} = Chronicle.run(id, {:spend, me, 4, "brenna", "a room"})
      assert purse(id, me) == 6
      assert [%{"why" => "a room"}] = Facts.facts(rows(id), "spend")
    end
  end

  test "\"Yes.\" to an NPC's open offer completes the trade through the chronicle",
       %{id: id, me: me} do
    reads(%{"Yes." => "/accept"})
    assert {:ok, _} = Chronicle.run(id, {:command, "brenna", "/offer stew"})

    assert {:ok, %{status: :chronicle, said: said}} = say(id, "Yes.")
    assert said.command == "/accept"
    assert held(id, me) == [{"knife", 2}, {"stew", 1}]
    assert purse(id, me) == 5
  end

  describe "haggle and bundle" do
    # The turn pipeline fixture tp-r01 (Brenna sells ale at the Valley Inn),
    # with the player's words changed. The replay plays the buy that the
    # intent step reads; the chronicle refuses it and the clock stays.
    setup do
      on_exit(fn ->
        System.put_env("LLM_PROVIDER", "mock")
        System.delete_env("XAI_API_KEY")
      end)
    end

    for {name, text} <- [
          haggle: "I haggle with Brenna: one copper for the ale, not two.",
          bundle: "I buy the ale and a bowl of stew together for three copper."
        ] do
      test "a #{name} is refused, recorded as a refusal, and moves no goods" do
        item = fixture("tp-r01")
        [turn] = item["turns"]
        item = %{item | "turns" => [%{turn | "text" => unquote(text)}]}

        assert Replay.run(item) == :ok

        assert [%{payload: %{"reason" => reason, "input" => input}}] =
                 Repo.all(
                   from e in SessionEvent,
                     where: e.kind == "chronicle.refusal",
                     select: %{payload: e.payload}
                 )

        assert reason =~ "only by a command"
        assert input != ""
      end
    end
  end

  defp fixture(id) do
    "test/fixtures/turn_pipeline/items.jsonl"
    |> File.stream!()
    |> Enum.map(&Jason.decode!/1)
    |> Enum.find(&(&1["id"] == id))
  end
end
