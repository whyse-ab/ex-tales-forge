defmodule TalesForge.Game.Chronicle.GoodsTest do
  # Issue #922: quantities, all coins, /sell, /drop, /give, spend, open offers
  # and the starting chronicle, with no LLM or Jev.
  use TalesForge.DataCase, async: true

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Sessions
  alias TalesForge.World.Coins
  alias TalesForge.Game.Chronicle.TalkStub

  @world [
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
    %{"fact" => "thing", "id" => "marta", "name" => "Marta", "kind" => "person"},
    %{
      "fact" => "thing",
      "id" => "arrows",
      "name" => "arrows",
      "kind" => "item",
      "copper_value" => 2
    },
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item", "copper_value" => 6},
    %{"fact" => "thing", "id" => "stew", "name" => "stew", "kind" => "item"},
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
    %{"fact" => "at", "thing" => "marta", "place" => "cellar"},
    %{"fact" => "at", "thing" => "arrows", "place" => "gavin", "quantity" => 5},
    %{"fact" => "at", "thing" => "axe", "place" => "gavin", "quantity" => 1},
    %{"fact" => "thing", "id" => "bar_counter", "name" => "bar counter", "kind" => "container"},
    %{"fact" => "at", "thing" => "bar_counter", "place" => "inn"},
    %{"fact" => "stock_in", "seller" => "brenna", "container" => "bar_counter"},
    %{"fact" => "at", "thing" => "stew", "place" => "bar_counter", "quantity" => 3},
    %{"fact" => "purse", "who" => "gavin", "copper" => 523},
    %{"fact" => "purse", "who" => "brenna", "copper" => 20},
    %{"fact" => "price", "seller" => "brenna", "item" => "stew", "copper" => 5},
    %{"fact" => "price", "seller" => "brenna", "item" => "arrows", "copper" => 3}
  ]

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Chronicle goods"})
    id = session.id
    TalesForge.DataCase.clear_chronicle!(id)
    Instance.chronicle(id, {:seed, @world})
    on_exit(fn -> if pid = Instance.whereis(id), do: GenServer.stop(pid) end)
    %{id: id}
  end

  defp rows(id), do: Instance.chronicle(id, :chronicle)
  defp cmd(id, actor, input), do: ChronicleTyped.run(id, actor, input)
  defp held(id, who), do: for(s <- Chronicle.inventory(rows(id), who), do: {s.id, s.quantity})
  defp purse(id, who), do: Chronicle.purse(rows(id), who)
  defp tick(id), do: Chronicle.tick(rows(id))

  defp refusals(id),
    do: for(%{kind: "chronicle.refusal"} = row <- rows(id), do: row.payload["reason"])

  defp facts(id, fact), do: Facts.facts(rows(id), fact)

  defp allowed(id, actor) do
    Map.new(Instance.chronicle(id, {:allowed, actor}), &{&1.verb, &1.targets})
  end

  describe "sell" do
    test "/sell moves the item to the NPC and the price from the NPC to the actor", %{id: id} do
      assert {:ok, "You sell 2 arrows to Brenna for 6 copper."} =
               cmd(id, "gavin", "/sell 2 arrows to brenna")

      assert held(id, "gavin") == [{"arrows", 3}, {"axe", 1}]
      assert stock(id, "brenna") == [{"arrows", 2}, {"stew", 3}]
      assert purse(id, "gavin") == 529
      assert purse(id, "brenna") == 14
      assert tick(id) == 1
    end

    test "/sell with no number sells the whole stack, at the item's value when the NPC has no stock price",
         %{id: id} do
      assert {:ok, _} = cmd(id, "gavin", "/sell axe to brenna")
      assert stock(id, "brenna") == [{"axe", 1}, {"stew", 3}]
      assert purse(id, "gavin") == 529
    end

    test "/sell is refused when the actor does not carry the item", %{id: id} do
      assert {:refused, _} = cmd(id, "gavin", "/sell rope to brenna")
      assert refusals(id) == ["you carry no rope"]
      assert tick(id) == 0
    end

    test "/sell is refused when the NPC does not buy the item", %{id: id} do
      Instance.chronicle(
        id,
        {:seed, [%{"fact" => "buys", "buyer" => "brenna", "items" => ["stew"]}]}
      )

      assert {:refused, _} = cmd(id, "gavin", "/sell axe to brenna")
      assert refusals(id) == ["Brenna does not buy axe"]
      assert held(id, "gavin") == [{"arrows", 5}, {"axe", 1}]
      assert purse(id, "gavin") == 523
      assert tick(id) == 0
    end

    test "/sell is refused when the NPC has too little coin", %{id: id} do
      Instance.chronicle(id, {:seed, [%{"fact" => "purse", "who" => "brenna", "copper" => 1}]})
      assert {:refused, _} = cmd(id, "gavin", "/sell axe to brenna")
      assert refusals(id) == ["Brenna can't pay 6 copper (Brenna has 1 copper)."]
      assert tick(id) == 0
    end
  end

  describe "drop" do
    test "/drop moves part of a stack to the ground here", %{id: id} do
      assert {:ok, "You drop 2 arrows."} = cmd(id, "gavin", "/drop 2 arrows")
      assert held(id, "gavin") == [{"arrows", 3}, {"axe", 1}]
      assert Facts.ground(rows(id), "inn") |> Enum.map(&{&1.id, &1.quantity}) == [{"arrows", 2}]

      assert {:ok,
              "You are in inn. People here: a stranger. You see: bar counter. On the ground: arrows."} =
               cmd(id, "gavin", "/look")

      assert tick(id) == 1
    end

    test "/pick up 2 arrows picks up part of the stack on the ground", %{id: id} do
      cmd(id, "gavin", "/drop arrows")

      assert {:refused, _} = cmd(id, "gavin", "/pick up 6 arrows")
      assert refusals(id) == ["there are only 5 arrows"]

      assert {:ok, _} = cmd(id, "gavin", "/pick up 2 arrows")
      assert held(id, "gavin") == [{"arrows", 2}, {"axe", 1}]
      assert Facts.ground(rows(id), "inn") |> Enum.map(&{&1.id, &1.quantity}) == [{"arrows", 3}]
    end

    test "/drop is refused when the actor carries no such item, or asks for more than the stack",
         %{id: id} do
      assert {:refused, _} = cmd(id, "gavin", "/drop stew")
      assert {:refused, _} = cmd(id, "gavin", "/drop 6 arrows")
      assert refusals(id) == ["you carry no stew", "there are only 5 arrows"]
      assert held(id, "gavin") == [{"arrows", 5}, {"axe", 1}]
      assert tick(id) == 0
    end

    test "/drop moves coins from the actor's purse to the ground here", %{id: id} do
      before = purse(id, "gavin")
      assert {:ok, "You drop 5 copper."} = cmd(id, "gavin", "/drop 5 copper")
      assert purse(id, "gavin") == before - 5
      assert purse(id, "inn") == 5
      assert tick(id) == 1
    end

    test "/drop refuses coins when the actor has too little coin", %{id: id} do
      before = purse(id, "gavin")
      assert {:refused, _} = cmd(id, "gavin", "/drop #{before + 1} copper")
      assert purse(id, "gavin") == before
      assert purse(id, "inn") == 0
      assert tick(id) == 0
    end
  end

  describe "give" do
    test "/give moves an item to a present person", %{id: id} do
      assert {:ok, "You give the axe to Brenna."} = cmd(id, "gavin", "/give axe to brenna")
      assert held(id, "gavin") == [{"arrows", 5}]
      assert held(id, "brenna") == [{"axe", 1}]
      assert tick(id) == 1
    end

    test "/give moves coin to a present person", %{id: id} do
      assert {:ok, "You give 3 copper to Brenna."} = cmd(id, "gavin", "/give 3 copper to brenna")
      assert purse(id, "gavin") == 520
      assert purse(id, "brenna") == 23
      assert tick(id) == 1
    end

    test "/give is refused when the person is not present", %{id: id} do
      assert {:refused, _} = cmd(id, "gavin", "/give axe to marta")
      assert {:refused, _} = cmd(id, "gavin", "/give 3 copper to marta")
      assert refusals(id) == ["you see no marta here", "you see no marta here"]
      assert purse(id, "gavin") == 523
      assert tick(id) == 0
    end

    test "/give coin is refused when the actor has too little coin", %{id: id} do
      assert {:refused, _} = cmd(id, "gavin", "/give 2 gold to brenna")
      assert refusals(id) == ["You can't pay 2 gold (you have 1 gold 2 silver 3 copper)."]
      assert purse(id, "brenna") == 20
      assert tick(id) == 0
    end

    test "/give an item is refused when the actor does not carry it", %{id: id} do
      assert {:refused, _} = cmd(id, "gavin", "/give stew to brenna")
      assert refusals(id) == ["you carry no stew"]
      assert tick(id) == 0
    end
  end

  describe "spend" do
    test "the engine charges a cost to the purse and records it", %{id: id} do
      assert {:ok, "You pay 5 silver for training."} =
               Instance.chronicle(id, {:spend, "gavin", 50, "brenna", "training"})

      assert [%{"who" => "gavin", "to" => "brenna", "copper" => 50, "why" => "training"}] =
               facts(id, "spend")

      assert purse(id, "gavin") == 473
      assert purse(id, "brenna") == 70
      assert tick(id) == 1
    end

    test "a cost the actor cannot pay is refused", %{id: id} do
      assert {:refused, _} = Instance.chronicle(id, {:spend, "gavin", 600, nil, "a room"})
      assert refusals(id) == ["you have too little coin"]
      assert facts(id, "spend") == []
      assert purse(id, "gavin") == 523
      assert tick(id) == 0
    end
  end

  describe "buy with quantities" do
    test "/buy 2 stew from brenna buys two", %{id: id} do
      assert {:ok, _} = cmd(id, "gavin", "/buy 2 stew from brenna")
      assert stock(id, "brenna") == [{"stew", 1}]
      assert purse(id, "gavin") == 513
      assert purse(id, "brenna") == 30
    end

    test "/buy more than the stock is refused", %{id: id} do
      assert {:refused, _} = cmd(id, "gavin", "/buy 4 stew from brenna")
      assert refusals(id) == ["Brenna has only 3 left"]
      assert stock(id, "brenna") == [{"stew", 3}]
      assert tick(id) == 0
    end

    test "/buy more than a seller has moves no stock and no coin", %{id: id} do
      assert {:refused, _} = cmd(id, "gavin", "/buy 5 stew from brenna")
      assert refusals(id) == ["Brenna has only 3 left"]
      assert stock(id, "brenna") == [{"stew", 3}]
      assert purse(id, "gavin") == 523
      assert purse(id, "brenna") == 20
      assert tick(id) == 0
    end
  end

  describe "coins" do
    test "a purse of gold, silver and copper is counted and shown as gold, silver and copper",
         %{id: id} do
      assert Coins.coin_total_copper(%{"gold" => 1, "silver" => 2, "copper" => 3}) == 523
      assert purse(id, "gavin") == 523
      assert Facts.coins(rows(id), "gavin") == "1 gold 2 silver 3 copper"

      assert Coins.normalize_coins(%{"copper" => 523}) == %{
               "gold" => 1,
               "silver" => 2,
               "copper" => 3
             }
    end

    test "change across coin types: paying 3 copper from 1 silver leaves 7 copper", %{id: id} do
      Instance.chronicle(id, {:seed, [%{"fact" => "purse", "who" => "gavin", "copper" => 10}]})
      assert {:ok, _} = cmd(id, "gavin", "/give 3 copper to brenna")
      assert purse(id, "gavin") == 7
      assert Facts.coins(rows(id), "gavin") == "7 copper"

      assert Coins.deduct_coins(%{"silver" => 1}, 3) == %{"copper" => 7}
      assert Coins.add_coins(%{"copper" => 7}, 3) == %{"silver" => 1}
    end
  end

  describe "allowed commands" do
    test "allowed/2 lists the new verbs with only valid targets", %{id: id} do
      allowed = allowed(id, "gavin")
      assert allowed["/sell"] == ["arrows to brenna", "axe to brenna"]
      assert allowed["/drop"] == ["arrows", "axe"]
      assert allowed["/give"] == ["arrows to Brenna", "axe to Brenna", "1 copper to Brenna"]
      refute Map.has_key?(allowed, "/accept")
      refute Map.has_key?(allowed, "/decline")

      Instance.chronicle(
        id,
        {:seed, [%{"fact" => "buys", "buyer" => "brenna", "items" => ["arrows"]}]}
      )

      assert allowed(id, "gavin")["/sell"] == ["arrows to brenna"]
    end

    test "commands/2 names the new verbs, and /accept only while an offer is open", %{id: id} do
      commands = Allowed.commands(rows(id), "gavin")
      assert TalesForge.ChronicleMenu.line?(rows(id), "gavin", commands, "/sell axe to brenna")
      assert TalesForge.ChronicleMenu.line?(rows(id), "gavin", commands, "/drop arrows")
      assert TalesForge.ChronicleMenu.line?(rows(id), "gavin", commands, "/give axe to brenna")
      refute TalesForge.ChronicleMenu.line?(rows(id), "gavin", commands, "/accept")

      cmd(id, "brenna", "/offer stew")

      assert TalesForge.ChronicleMenu.line?(
               rows(id),
               "gavin",
               Allowed.commands(rows(id), "gavin"),
               "/accept"
             )

      assert TalesForge.ChronicleMenu.line?(
               rows(id),
               "gavin",
               Allowed.commands(rows(id), "gavin"),
               "/decline"
             )
    end
  end

  describe "open offers" do
    # An offer with no number offers one (decision 0028).
    test "an offer is booked as open between seller and listener", %{id: id} do
      cmd(id, "brenna", "/offer stew")

      assert %{
               status: :proposed,
               proposed_by: "brenna",
               seller: "brenna",
               to: "gavin",
               item: "stew",
               quantity: 1,
               copper: 5,
               exchange: %{
                 holder_a: "bar_counter",
                 holder_b: "gavin",
                 out_a: %{items: %{"stew" => 1}},
                 out_b: %{coins: 5}
               }
             } = Chronicle.open_offer(rows(id), "gavin")

      assert allowed(id, "gavin")["/accept"] == []
      assert allowed(id, "gavin")["/decline"] == []
    end

    test "/accept buys the offered goods through the checks of a buy", %{id: id} do
      cmd(id, "brenna", "/offer stew")
      assert {:ok, _} = cmd(id, "gavin", "/accept")
      assert stock(id, "brenna") == [{"stew", 2}]
      assert purse(id, "gavin") == 518
      assert purse(id, "brenna") == 25
      assert Chronicle.open_offer(rows(id), "gavin") == nil
      assert tick(id) == 2
    end

    test "/accept is refused when the stock is gone, with no tick", %{id: id} do
      cmd(id, "brenna", "/offer stew")
      Instance.chronicle(id, {:seed, [%{"fact" => "at", "thing" => "stew", "place" => "gone"}]})
      tick = tick(id)

      assert {:refused, _} = cmd(id, "gavin", "/accept")
      assert refusals(id) == ["Brenna has no stew"]
      assert purse(id, "gavin") == 523
      assert tick(id) == tick
    end

    test "/accept is refused when the stock falls below the offer, and nothing moves", %{id: id} do
      cmd(id, "brenna", "/offer 3 stew")

      Instance.chronicle(
        id,
        {:seed, [%{"fact" => "at", "thing" => "stew", "place" => "bar_counter", "quantity" => 2}]}
      )

      tick = tick(id)

      assert {:refused, _} = cmd(id, "gavin", "/accept")
      assert refusals(id) == ["Brenna has only 2 left"]
      assert purse(id, "gavin") == 523
      assert purse(id, "brenna") == 20
      assert tick(id) == tick
    end

    test "/accept is refused when the coin is gone, with no tick", %{id: id} do
      cmd(id, "brenna", "/offer stew")
      Instance.chronicle(id, {:seed, [%{"fact" => "purse", "who" => "gavin", "copper" => 2}]})

      assert {:refused, _} = cmd(id, "gavin", "/accept")
      assert refusals(id) == ["You can't pay 5 copper (you have 2 copper)."]
      assert stock(id, "brenna") == [{"stew", 3}]
      assert tick(id) == 0
    end

    test "/decline closes the offer and nothing moves", %{id: id} do
      cmd(id, "brenna", "/offer stew")
      assert {:ok, _} = cmd(id, "gavin", "/decline")
      assert Chronicle.open_offer(rows(id), "gavin") == nil
      assert stock(id, "brenna") == [{"stew", 3}]
      assert purse(id, "gavin") == 523
      assert {:refused, _} = cmd(id, "gavin", "/accept")
      assert refusals(id) == ["no offer is open"]
    end

    test "a new offer to the same listener replaces the old one", %{id: id} do
      cmd(id, "brenna", "/offer stew")
      cmd(id, "brenna", "/offer 2 stew")
      assert %{item: "stew", quantity: 2, copper: 10} = Chronicle.open_offer(rows(id), "gavin")
    end
  end

  describe "the two-step rule" do
    setup do
      TalkStub.put(:pid, self())
      TalkStub.put(:reads, %{"Yes." => "/accept"})
      :ok
    end

    test "\"Yes.\" with an open offer accepts, and the goods and coin move", %{id: id} do
      cmd(id, "brenna", "/offer stew")
      said = Talk.player(id, "gavin", "Yes.")
      assert %Command{verb: :accept} = said.command
      assert stock(id, "brenna") == [{"stew", 2}]
      assert purse(id, "gavin") == 518
    end

    test "\"Yes.\" with no open offer is just talk and nothing moves", %{id: id} do
      before = rows(id)
      said = Talk.player(id, "gavin", "Yes.")
      assert %{command: nil, outcome: :speech, facts: []} = said
      assert rows(id) == before
    end
  end

  describe "starting chronicle" do
    test "a new session starts its chronicle from its characters", %{id: _} do
      {:ok, session} = Sessions.create_session(%{name: "Starting chronicle"})
      id = session.id
      on_exit(fn -> if pid = Instance.whereis(id), do: GenServer.stop(pid) end)

      rows = Instance.chronicle(id, :chronicle)
      assert [%{"fact" => "started"}] = Facts.facts(rows, "started")
      characters = Repo.all(from c in GameCharacter, where: c.game_session_id == ^id)

      for c <- characters do
        assert c.id in Facts.people(rows)
        assert Facts.place(rows, c.id) == c.location_id
        assert Chronicle.purse(rows, c.id) == Coins.coin_total_copper(starting(c)["coins"] || %{})

        # Start.Goods splits the goods: the stock at the holder, the rest with the character.
        {held, stock} =
          starting(c)
          |> Chronicle.Start.Goods.of(c.id, "stock")
          |> Enum.split_with(&(&1.holder == c.id))

        assert held_rows(rows, c.id) == goods_rows(held)
        assert stock_rows(rows, c.id) == goods_rows(stock)
      end

      player = Enum.find(characters, &(&1.controller in ~w(player bot)))
      assert held_rows(rows, player.id) != []

      marta = Enum.find(characters, &(&1.slug == "marta_kellen"))
      assert Facts.price(rows, marta.id, "ale_mug") == 2
      assert Facts.served?(rows, marta.id, "ale_mug")
      assert Facts.quantity(rows, "ale_mug", Facts.stock_holder(rows, marta.id)) == 99

      # A second read adds nothing.
      assert Instance.chronicle(id, :chronicle) == rows
    end

    test "an NPC that joins later gets its facts", %{id: _} do
      {:ok, session} = Sessions.create_session(%{name: "Joining NPC"})
      id = session.id
      on_exit(fn -> if pid = Instance.whereis(id), do: GenServer.stop(pid) end)
      rows = Instance.chronicle(id, :chronicle)

      {:ok, npc} =
        %GameCharacter{}
        |> GameCharacter.changeset(%{
          game_session_id: id,
          slug: "late_trader",
          name: "Late Trader",
          controller: "gm",
          maslow_level: "safety",
          location_id: "weary_pilgrim",
          definition: %{
            "coins" => %{"silver" => 3},
            "stock" => [
              %{"id" => "torch", "name" => "torch", "quantity" => 4, "price_copper" => 1}
            ]
          }
        })
        |> Repo.insert()

      _ = Characters.list(id)
      # The starting facts are written when a character joins, at the start of a turn.
      later = Instance.chronicle(id, :start)
      assert length(later) > length(rows)
      assert npc.id in Facts.people(later)
      assert Chronicle.purse(later, npc.id) == 30
      assert Facts.quantity(later, "torch", Facts.stock_holder(later, npc.id)) == 4
      assert Facts.price(later, npc.id, "torch") == 1
    end
  end

  defp held_rows(rows, who),
    do: rows |> Chronicle.inventory(who) |> Enum.map(&{&1.id, &1.quantity}) |> Enum.sort()

  defp stock(id, who),
    do: for(s <- Facts.stock(rows(id), who), do: {s.id, s.quantity})

  defp stock_rows(rows, who),
    do: rows |> Facts.stock(who) |> Enum.map(&{&1.id, &1.quantity}) |> Enum.sort()

  defp goods_rows(goods), do: goods |> Enum.map(&{&1.id, &1.quantity}) |> Enum.sort()

  # The starting goods and coins of a character are in its definition (#921).
  defp starting(c), do: c.definition || %{}
  # Issue #1084 (decision 0081): every trade line states the price in the fewest coins.
  describe "trade lines in the fewest coins" do
    defp price(id, item, copper),
      do:
        Instance.chronicle(
          id,
          {:seed,
           [%{"fact" => "price", "seller" => "brenna", "item" => item, "copper" => copper}]}
        )

    test "/buy at 30 copper says 3 silver, and at 512 copper says 1 gold 1 silver 2 copper",
         %{id: id} do
      price(id, "stew", 30)
      assert {:ok, "You buy " <> line} = cmd(id, "gavin", "/buy stew from brenna")
      assert line =~ ~r/ for 3 silver\.$/
      price(id, "stew", 512)
      Instance.chronicle(id, {:seed, [%{"fact" => "purse", "who" => "gavin", "copper" => 600}]})
      assert {:ok, "You buy " <> line} = cmd(id, "gavin", "/buy stew from brenna")
      assert line =~ ~r/ for 1 gold 1 silver 2 copper\.$/
    end

    test "/sell for 512 copper says 1 gold 1 silver 2 copper", %{id: id} do
      price(id, "arrows", 256)
      Instance.chronicle(id, {:seed, [%{"fact" => "purse", "who" => "brenna", "copper" => 600}]})

      assert {:ok, "You sell 2 arrows to Brenna for 1 gold 1 silver 2 copper."} =
               cmd(id, "gavin", "/sell 2 arrows to brenna")
    end

    test "/offer and /accept at 30 copper say 3 silver", %{id: id} do
      price(id, "stew", 30)
      assert {:ok, offer} = cmd(id, "brenna", "/offer stew")
      assert offer =~ ~r/ for 3 silver\.$/
      assert {:ok, accept} = cmd(id, "gavin", "/accept")
      assert accept =~ ~r/ for 3 silver\.$/
    end
  end
end
