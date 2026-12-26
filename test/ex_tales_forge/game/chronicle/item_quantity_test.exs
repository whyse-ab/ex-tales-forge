defmodule TalesForge.Game.Chronicle.ItemQuantityTest do
  @moduledoc """
  Issue #1302: natural-language item commands honour the quantity the player
  asks for. The adapter is the Talk stub, and its item slot answers the bare
  item name, as real Jev does.
  """
  use TalesForge.DataCase, async: true

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Chronicle.TalkStub
  alias TalesForge.Scenario

  @keeper Ids.keeper_id()
  @ale Ids.inventory_item_id(@keeper, "Ale")

  setup do
    TalkStub.put(:pid, self())
    s = Scenario.new(:tin_valley)

    %{
      s: s,
      id: s.session,
      me: s.actor,
      keeper: Scenario.id(s, @keeper),
      ness: ness(s.session)
    }
  end

  defp rows(id), do: Chronicle.load(id)
  defp held(id, who, item), do: Facts.quantity(rows(id), item, who)
  defp purse(id, who), do: Chronicle.purse(rows(id), who)
  defp name(id, x), do: Facts.name(rows(id), x)
  defp word(id, x), do: name(id, x) |> String.downcase()

  defp reads(text, answers),
    do: TalkStub.put(:reads, Map.put(TalkStub.get(:reads, %{}), text, answers))

  # Ness Corrow is the person here who is not a trader and carries a longsword.
  defp ness(id) do
    rows = rows(id)

    Enum.find(Facts.people(rows), fn person ->
      Enum.any?(Facts.inventory(rows, person), &(&1.name == "well-oiled longsword"))
    end)
  end

  defp seed(id, facts), do: Chronicle.run(id, {:seed, facts})

  test "1: buy all 50 is refused when the seller has fewer", %{id: id, me: me, keeper: keeper} do
    holder = Facts.stock_holder(rows(id), keeper)
    seed(id, [%{"fact" => "at", "thing" => @ale, "place" => holder, "quantity" => 10}])
    text = "buy all 50 #{word(id, @ale)}s"
    reads(text, %{verb: "/buy", item: word(id, @ale), person: word(id, keeper)})
    before = {held(id, me, @ale), purse(id, me)}

    said = Talk.player(id, me, text)

    assert {:refused, reason} = said.outcome
    assert reason =~ "only 10 left"
    assert {held(id, me, @ale), purse(id, me)} == before
  end

  test "2: hand one of my ales gives one", %{id: id, me: me, ness: ness} do
    seed(id, [%{"fact" => "at", "thing" => @ale, "place" => me, "quantity" => 2}])
    text = "hand one of my #{word(id, @ale)}s to #{name(id, ness)}"
    reads(text, %{verb: "/give", item: word(id, @ale), person: word(id, ness)})

    said = Talk.player(id, me, text)

    assert {:ok, reply} = said.outcome
    assert reply == "You give the #{name(id, @ale)} to #{name(id, ness)}."
    assert held(id, me, @ale) == 1
    assert held(id, ness, @ale) == 1
  end

  defp forge(id) do
    Talk.player(id, Chronicle.Cast.player(id), "/go market square")
    Talk.player(id, Chronicle.Cast.player(id), "/go smithy")

    smith =
      Enum.find(Facts.people(rows(id)), fn person ->
        Facts.place(rows(id), person) == "smithy" and Facts.stock(rows(id), person) != []
      end)

    sword = Enum.find(Facts.stock(rows(id), smith), &(&1.name == "Short sword")).id

    {smith, sword}
  end

  test "3 and 4: I'll take five short swords, and the follow-up", %{id: id, me: me} do
    {smith, sword} = forge(id)
    assert Facts.place(rows(id), me) == "smithy"
    text = "I'll take five #{word(id, sword)}s, please."
    reads(text, %{verb: "/buy", item: word(id, sword), person: word(id, smith)})
    before = {held(id, me, sword), purse(id, me)}

    said = Talk.player(id, me, text)
    assert {:refused, reason} = said.outcome
    assert reason =~ "only 1 left"
    assert {held(id, me, sword), purse(id, me)} == before

    next = "Actually, make it five more #{word(id, sword)}s."
    reads(next, %{verb: "/buy", item: word(id, sword), person: word(id, smith)})
    said = Talk.player(id, me, next)

    assert %Command{verb: :buy, what: {5, ^sword}} = said.command
    assert {:refused, reason} = said.outcome
    assert reason == "#{name(id, smith)} has only 1 left"
    assert {held(id, me, sword), purse(id, me)} == before
  end

  test "5: sell two, drop two and pick up two move exactly two", %{id: id, me: me} do
    {smith, _sword} = forge(id)
    knife = Ids.player_item_id("hunting knife")
    seed(id, [%{"fact" => "at", "thing" => knife, "place" => me, "quantity" => 5}])
    knives = "#{word(id, knife)}s"

    text = "sell two #{knives} to #{name(id, smith)}"
    reads(text, %{verb: "/sell", item: word(id, knife), person: word(id, smith)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, knife) == 3

    text = "drop two #{knives}"
    reads(text, %{verb: "/drop", item: word(id, knife)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, knife) == 1
    place = Facts.place(rows(id), me)
    assert Facts.quantity(rows(id), knife, place) == 2

    text = "pick up two #{knives}"
    reads(text, %{verb: "/pick up", item: word(id, knife)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, knife) == 3
    assert Facts.quantity(rows(id), knife, place) == 0
  end

  test "6: no number keeps decision 0028", %{id: id, me: me, keeper: keeper, ness: ness} do
    text = "buy #{word(id, @ale)}"
    reads(text, %{verb: "/buy", item: word(id, @ale), person: word(id, keeper)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, @ale) == 1

    seed(id, [%{"fact" => "at", "thing" => @ale, "place" => me, "quantity" => 3}])
    text = "give #{word(id, @ale)} to #{name(id, ness)}"
    reads(text, %{verb: "/give", item: word(id, @ale), person: word(id, ness)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, @ale) == 0
    assert held(id, ness, @ale) == 3
  end

  test "7: slash commands read number words", %{id: id, me: me, ness: ness, keeper: keeper} do
    ale = word(id, @ale)
    said = Talk.player(id, me, "/buy five #{ale}")
    assert {:ok, _reply} = said.outcome
    assert held(id, me, @ale) == 5

    said = Talk.player(id, me, "/give one #{ale} to #{word(id, ness)}")
    assert {:ok, reply} = said.outcome
    assert reply == "You give the #{name(id, @ale)} to #{name(id, ness)}."
    assert held(id, me, @ale) == 4
    assert held(id, ness, @ale) == 1

    holder = Facts.stock_holder(rows(id), keeper)
    seed(id, [%{"fact" => "at", "thing" => @ale, "place" => holder, "quantity" => 10}])
    said = Talk.player(id, me, "/buy all 50 #{ale}")
    assert {:refused, reason} = said.outcome
    assert reason =~ "only 10 left"
    assert held(id, me, @ale) == 4
  end
end
