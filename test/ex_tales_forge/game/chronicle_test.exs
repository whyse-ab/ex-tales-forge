defmodule TalesForge.Game.ChronicleTest do
  # Spike #914: stew trade as a typed MUD on a chronicle, with no LLM.
  use TalesForge.DataCase, async: false

  alias TalesForge.Game.Instance
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions

  @world [
    %{"fact" => "thing", "id" => "gavin", "name" => "Gavin", "kind" => "person"},
    %{"fact" => "thing", "id" => "brenna", "name" => "Brenna", "kind" => "person"},
    %{"fact" => "thing", "id" => "axe", "name" => "axe", "kind" => "item"},
    %{"fact" => "thing", "id" => "pouch", "name" => "small pouch", "kind" => "item"},
    %{"fact" => "thing", "id" => "stew", "name" => "stew", "kind" => "item"},
    %{"fact" => "thing", "id" => "rope", "name" => "rope", "kind" => "item"},
    %{"fact" => "at", "thing" => "gavin", "place" => "inn"},
    %{"fact" => "at", "thing" => "brenna", "place" => "inn"},
    %{"fact" => "at", "thing" => "axe", "place" => "inn"},
    %{"fact" => "at", "thing" => "pouch", "place" => "inn"},
    %{"fact" => "thing", "id" => "bar_counter", "name" => "bar counter", "kind" => "container"},
    %{"fact" => "at", "thing" => "bar_counter", "place" => "inn"},
    %{"fact" => "stock_in", "seller" => "brenna", "container" => "bar_counter"},
    %{"fact" => "at", "thing" => "stew", "place" => "bar_counter"},
    %{"fact" => "at", "thing" => "rope", "place" => "cellar"},
    %{"fact" => "purse", "who" => "gavin", "copper" => 10},
    %{"fact" => "purse", "who" => "brenna", "copper" => 20},
    %{"fact" => "price", "seller" => "brenna", "item" => "stew", "copper" => 5},
    %{"fact" => "served", "seller" => "brenna", "item" => "stew"}
  ]

  setup do
    {:ok, session} = Sessions.create_session(%{name: "Chronicle spike"})
    TalesForge.DataCase.clear_chronicle!(session.id)
    Instance.chronicle(session.id, {:seed, @world})
    on_exit(fn -> stop(session.id) end)
    %{id: session.id}
  end

  defp stop(id) do
    case Instance.whereis(id) do
      nil ->
        :ok

      pid ->
        ref = Process.monitor(pid)
        GenServer.stop(pid)
        assert_receive {:DOWN, ^ref, :process, ^pid, _reason}, 2_000
        :ok
    end
  end

  defp await_stopped(id, tries \\ 200) do
    cond do
      Instance.whereis(id) == nil -> true
      tries == 0 -> false
      true -> Process.sleep(10) && await_stopped(id, tries - 1)
    end
  end

  defp touch(id, kind) do
    query = from e in SessionEvent, where: e.game_session_id == ^id and e.kind == ^kind
    Repo.update_all(query, set: [actor: "changed"])
  end

  defp stack(id), do: %{id: id, name: id, quantity: 1}
  defp rows(id), do: Instance.chronicle(id, :chronicle)
  defp cmd(id, input), do: ChronicleTyped.run(id, "gavin", input)
  defp refusals(id), do: for(%{kind: "chronicle.refusal"} = row <- rows(id), do: row.payload)

  test "/look is a glance at what Gavin perceives, with no contents of the bar counter", %{id: id} do
    assert {:ok,
            "You are in inn. People here: a stranger. You see: bar counter. On the ground: axe; small pouch."} =
             cmd(id, "/look")
  end

  test "/pick up axe moves the axe to Gavin's derived inventory", %{id: id} do
    assert {:ok, _} = cmd(id, "/pick up axe")
    assert Chronicle.inventory(rows(id), "gavin") == [stack("axe")]

    assert {:ok,
            "You are in inn. People here: a stranger. You see: bar counter. On the ground: small pouch."} =
             cmd(id, "/look")
  end

  test "/buy stew from brenna books the facts and moves the coins", %{id: id} do
    before = length(rows(id))
    assert {:ok, _} = cmd(id, "/buy stew from brenna")
    new = Enum.drop(rows(id), before)

    assert Enum.map(new, &{&1.kind, &1.payload["fact"]}) ==
             [
               {"chronicle.fact", "at"},
               {"chronicle.fact", "at"},
               {"chronicle.fact", "purse"},
               {"chronicle.fact", "purse"}
             ]

    assert Enum.map(Enum.take(new, 2), & &1.payload) == [
             %{"fact" => "at", "thing" => "stew", "place" => "bar_counter", "quantity" => 0},
             %{"fact" => "at", "thing" => "stew", "place" => "gavin", "quantity" => 1}
           ]

    assert Chronicle.inventory(rows(id), "brenna") == []
    assert Chronicle.inventory(rows(id), "gavin") == [stack("stew")]
    assert Chronicle.purse(rows(id), "gavin") == 5
    assert Chronicle.purse(rows(id), "brenna") == 25
    assert Chronicle.tick(rows(id)) == 1
  end

  test "/buy is refused when Brenna has no stock", %{id: id} do
    Instance.chronicle(id, {:seed, [%{"fact" => "at", "thing" => "stew", "place" => "gone"}]})
    tick = Chronicle.tick(rows(id))

    assert {:refused, reply} = cmd(id, "/buy stew from brenna")
    assert reply =~ "no stew"
    assert [%{"reason" => "Brenna has no stew", "actor" => "gavin"}] = refusals(id)
    assert Chronicle.purse(rows(id), "gavin") == 10
    assert Chronicle.purse(rows(id), "brenna") == 20
    assert Chronicle.tick(rows(id)) == tick
  end

  test "/buy is refused when Gavin has no coin", %{id: id} do
    Instance.chronicle(id, {:seed, [%{"fact" => "purse", "who" => "gavin", "copper" => 2}]})

    assert {:refused, _} = cmd(id, "/buy stew from brenna")
    assert [%{"reason" => "You can't pay 5 copper (you have 2 copper)."}] = refusals(id)
    assert Facts.stock(rows(id), "brenna") == [stack("stew")]
    assert Chronicle.purse(rows(id), "gavin") == 2
    assert Chronicle.purse(rows(id), "brenna") == 20
    assert Chronicle.tick(rows(id)) == 0
  end

  test "an item Gavin cannot perceive does not resolve", %{id: id} do
    assert {:refused, _} = cmd(id, "/pick up rope")
    assert [%{"reason" => "you see no rope here"}] = refusals(id)
    assert Chronicle.inventory(rows(id), "gavin") == []
  end

  test "text without a slash does not go to the engine", %{id: id} do
    before = rows(id)
    # The engine takes a `Command` only (#995): typed words that are no
    # slash command never reach it.
    assert catch_exit(Instance.chronicle(id, {:command, "gavin", "I look around"}))
    assert rows(id) == before
  end

  # Brenna's stew is her stock, so /pick up leaves it out (#997).
  test "allowed commands offer /pick up axe only while the axe is perceivable", %{id: id} do
    assert %{verb: "/pick up", targets: ["axe", "small pouch"]} =
             Enum.find(Instance.chronicle(id, {:allowed, "gavin"}), &(&1.verb == "/pick up"))

    cmd(id, "/pick up axe")

    assert %{targets: ["small pouch"]} =
             Enum.find(Instance.chronicle(id, {:allowed, "gavin"}), &(&1.verb == "/pick up"))
  end

  test "allowed /buy targets are only the stock the NPC has", %{id: id} do
    assert %{targets: ["stew from brenna"]} =
             Enum.find(Instance.chronicle(id, {:allowed, "gavin"}), &(&1.verb == "/buy"))

    cmd(id, "/buy stew from brenna")
    refute Enum.any?(Instance.chronicle(id, {:allowed, "gavin"}), &(&1.verb == "/buy"))
  end

  test "/offer stew from Brenna is an offer fact at her price; nothing moves", %{id: id} do
    assert {{:ok, "Brenna offers the stew for 5 copper."}, [row]} =
             ChronicleTyped.resolve(id, "brenna", "/offer stew")

    assert row.payload == %{
             "fact" => "offer",
             "status" => "proposed",
             "proposed_by" => "brenna",
             "to" => "gavin",
             "exchange" => %{
               "holder_a" => "bar_counter",
               "holder_b" => "gavin",
               "out_a" => %{"items" => %{"stew" => 1}},
               "out_b" => %{"coins" => 5}
             }
           }

    assert Facts.stock(rows(id), "brenna") == [stack("stew")]
    assert Chronicle.purse(rows(id), "gavin") == 10
  end

  test "/offer is refused for an item the seller does not have or does not sell", %{id: id} do
    assert {:refused, _} = ChronicleTyped.run(id, "brenna", "/offer rope")
    assert {:refused, _} = ChronicleTyped.run(id, "gavin", "/offer axe")
    cmd(id, "/pick up axe")
    assert {:refused, _} = ChronicleTyped.run(id, "gavin", "/offer axe")

    assert Enum.map(refusals(id), & &1["reason"]) ==
             ["Brenna has no rope", "Gavin has no axe", "Gavin has no axe"]
  end

  test "Brenna's allowed moves offer only her stock with a price", %{id: id} do
    assert %{targets: ["stew"]} =
             Enum.find(Instance.chronicle(id, {:allowed, "brenna"}), &(&1.verb == "/offer"))

    assert Facts.items_for_sale(rows(id), "brenna") == [%{item: "stew", copper: 5}]

    assert TalesForge.ChronicleMenu.line?(
             rows(id),
             "brenna",
             Allowed.commands(rows(id), "brenna"),
             "/offer rope"
           )
  end

  test "facts survive a restart of Game.Instance", %{id: id} do
    cmd(id, "/pick up axe")
    cmd(id, "/buy stew from brenna")
    before = {Chronicle.inventory(rows(id), "gavin"), Chronicle.purse(rows(id), "gavin")}
    pid = Instance.whereis(id)

    stop(id)
    # The Registry drops the name on its own monitor, just after.
    assert await_stopped(id)

    assert {Chronicle.inventory(rows(id), "gavin"), Chronicle.purse(rows(id), "gavin")} == before
    assert before == {[stack("axe"), stack("stew")], 5}
    assert Instance.whereis(id) != pid
    assert rows(id) == Chronicle.load(id)
  end

  test "the database rejects an update of a chronicle fact", %{id: id} do
    assert_raise Postgrex.Error, ~r/append-only/, fn -> touch(id, "chronicle.fact") end
  end

  test "the database still updates a session event that is not in the chronicle", %{id: id} do
    Repo.insert!(%SessionEvent{game_session_id: id, kind: "world_fact", tick: 0})
    assert {1, nil} = touch(id, "world_fact")
  end
end
