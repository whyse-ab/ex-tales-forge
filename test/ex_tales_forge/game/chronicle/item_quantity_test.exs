defmodule TalesForge.Game.Chronicle.ItemQuantityTest do
  @moduledoc """
  Issue #1302: natural-language item commands honour the quantity the player
  asks for. The adapter is the Talk stub, and its item slot answers the bare
  item name, as real Jev does.

  The tests are generic trade tests: they pick the seller, the offered item,
  the other character and the carried item by role from the chronicle, not by
  adventure content names.
  """
  use TalesForge.DataCase, async: true

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Chronicle.TalkStub
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Scenario

  setup do
    TalkStub.put(:pid, self())
    s = Scenario.new(:tin_valley)
    rows = rows(s.session)
    here = Facts.place(rows, s.actor)

    # A seller: a person with priced stock. Prefer one at the player's place.
    sellers =
      for person <- Facts.people(rows),
          person != s.actor,
          offered(rows, person) != [],
          do: person

    seller = Enum.find(sellers, &(Facts.place(rows, &1) == here)) || List.first(sellers)

    # An item the seller offers, the cheapest one, so the player can pay for several.
    offer = rows |> offered(seller) |> Enum.min_by(&elem(&1, 1)) |> elem(0)

    # A non-trader character at the player's place.
    other =
      Enum.find(Facts.people(rows), fn person ->
        person != s.actor and person not in sellers and Facts.place(rows, person) == here
      end)

    # A buyer: a seller who buys an item the player carries, with that item.
    # Prefer a buyer at the player's place.
    carried_ids = rows |> Facts.inventory(s.actor) |> Enum.map(& &1.id)

    buyers =
      for person <- sellers,
          item = Enum.find(carried_ids, &Facts.buys?(rows, person, &1)),
          item != nil,
          do: {person, item}

    {buyer, carried} =
      Enum.find(buyers, fn {person, _item} -> Facts.place(rows, person) == here end) ||
        List.first(buyers)

    %{
      s: s,
      id: s.session,
      me: s.actor,
      seller: seller,
      offer: offer,
      other: other,
      buyer: buyer,
      carried: carried
    }
  end

  defp offered(rows, seller) do
    for %{id: item} <- Facts.stock(rows, seller),
        price = Facts.price(rows, seller, item),
        is_integer(price),
        do: {item, price}
  end

  defp rows(id), do: Chronicle.load(id)
  defp held(id, who, item), do: Facts.quantity(rows(id), item, who)
  defp purse(id, who), do: Chronicle.purse(rows(id), who)
  defp name(id, x), do: Facts.name(rows(id), x)
  defp word(id, x), do: name(id, x) |> String.downcase()
  defp plural(id, item), do: word(id, item) <> "s"

  defp reads(text, answers),
    do: TalkStub.put(:reads, Map.put(TalkStub.get(:reads, %{}), text, answers))

  defp seed(id, facts), do: Chronicle.run(id, {:seed, facts})

  defp seed_stock(id, {seller, item}, quantity) do
    holder = Facts.stock_holder(rows(id), seller)
    seed(id, [%{"fact" => "at", "thing" => item, "place" => holder, "quantity" => quantity}])
  end

  # Walks the player to the seller's place, one exit at a time, by place name.
  defp go_to_seller(id, me, seller) do
    here = Facts.place(rows(id), me)
    there = Facts.place(rows(id), seller)

    if here != there do
      {:ok, next} = Movement.route(Facts.world(rows(id)), here, there)
      place_name = Facts.world(rows(id))["locations"][next]["name"]
      Talk.player(id, me, "/go " <> String.downcase(place_name))
      go_to_seller(id, me, seller)
    end
  end

  test "1: buy all 50 is refused when the seller has fewer", %{
    id: id,
    me: me,
    seller: seller,
    offer: offer
  } do
    go_to_seller(id, me, seller)
    seed_stock(id, {seller, offer}, 10)
    text = "buy all 50 #{plural(id, offer)}"
    reads(text, %{verb: "/buy", item: word(id, offer), person: word(id, seller)})
    before = {held(id, me, offer), purse(id, me)}

    said = Talk.player(id, me, text)

    assert {:refused, reason} = said.outcome
    assert reason =~ "only 10 left"
    assert {held(id, me, offer), purse(id, me)} == before
  end

  test "2: hand one of my items gives one", %{id: id, me: me, other: other, offer: offer} do
    seed(id, [%{"fact" => "at", "thing" => offer, "place" => me, "quantity" => 2}])
    text = "hand one of my #{plural(id, offer)} to #{name(id, other)}"
    reads(text, %{verb: "/give", item: word(id, offer), person: word(id, other)})

    said = Talk.player(id, me, text)

    assert {:ok, reply} = said.outcome
    assert reply == "You give the #{name(id, offer)} to #{name(id, other)}."
    assert held(id, me, offer) == 1
    assert held(id, other, offer) == 1
  end

  test "3 and 4: I'll take five, and the follow-up", %{
    id: id,
    me: me,
    seller: seller,
    offer: offer
  } do
    go_to_seller(id, me, seller)
    seed_stock(id, {seller, offer}, 1)
    assert Facts.place(rows(id), me) == Facts.place(rows(id), seller)
    text = "I'll take five #{plural(id, offer)}, please."
    reads(text, %{verb: "/buy", item: word(id, offer), person: word(id, seller)})
    before = {held(id, me, offer), purse(id, me)}

    said = Talk.player(id, me, text)
    assert {:refused, reason} = said.outcome
    assert reason =~ "only 1 left"
    assert {held(id, me, offer), purse(id, me)} == before

    next = "Actually, make it five more #{plural(id, offer)}."
    reads(next, %{verb: "/buy", item: word(id, offer), person: word(id, seller)})
    said = Talk.player(id, me, next)

    assert %Command{verb: :buy, what: {5, ^offer}} = said.command
    assert {:refused, reason} = said.outcome
    assert reason == "#{name(id, seller)} has only 1 left"
    assert {held(id, me, offer), purse(id, me)} == before
  end

  test "5: sell two, drop two and pick up two move exactly two", %{
    id: id,
    me: me,
    buyer: buyer,
    carried: carried
  } do
    go_to_seller(id, me, buyer)
    seed(id, [%{"fact" => "at", "thing" => carried, "place" => me, "quantity" => 5}])
    items = plural(id, carried)

    text = "sell two #{items} to #{name(id, buyer)}"
    reads(text, %{verb: "/sell", item: word(id, carried), person: word(id, buyer)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, carried) == 3

    text = "drop two #{items}"
    reads(text, %{verb: "/drop", item: word(id, carried)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, carried) == 1
    place = Facts.place(rows(id), me)
    assert Facts.quantity(rows(id), carried, place) == 2

    text = "pick up two #{items}"
    reads(text, %{verb: "/pick up", item: word(id, carried)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, carried) == 3
    assert Facts.quantity(rows(id), carried, place) == 0
  end

  test "6: no number keeps decision 0028", %{
    id: id,
    me: me,
    seller: seller,
    other: other,
    offer: offer
  } do
    go_to_seller(id, me, seller)
    text = "buy #{word(id, offer)}"
    reads(text, %{verb: "/buy", item: word(id, offer), person: word(id, seller)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, offer) == 1

    seed(id, [%{"fact" => "at", "thing" => offer, "place" => me, "quantity" => 3}])
    text = "give #{word(id, offer)} to #{name(id, other)}"
    reads(text, %{verb: "/give", item: word(id, offer), person: word(id, other)})
    said = Talk.player(id, me, text)
    assert {:ok, _reply} = said.outcome
    assert held(id, me, offer) == 0
    assert held(id, other, offer) == 3
  end

  test "7: slash commands read number words", %{
    id: id,
    me: me,
    other: other,
    seller: seller,
    offer: offer
  } do
    go_to_seller(id, me, seller)
    item = word(id, offer)
    said = Talk.player(id, me, "/buy five #{item}")
    assert {:ok, _reply} = said.outcome
    assert held(id, me, offer) == 5

    said = Talk.player(id, me, "/give one #{item} to #{word(id, other)}")
    assert {:ok, reply} = said.outcome
    assert reply == "You give the #{name(id, offer)} to #{name(id, other)}."
    assert held(id, me, offer) == 4
    assert held(id, other, offer) == 1

    seed_stock(id, {seller, offer}, 10)
    said = Talk.player(id, me, "/buy all 50 #{item}")
    assert {:refused, reason} = said.outcome
    assert reason =~ "only 10 left"
    assert held(id, me, offer) == 4
  end
end
