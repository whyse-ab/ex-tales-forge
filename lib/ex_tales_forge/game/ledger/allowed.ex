defmodule TalesForge.Game.Ledger.Allowed do
  @moduledoc """
  Issue #922 (decision 0025): the commands a character can use now
  (for the slash chips of #916) and every command it can name
  (for Jev, #915), read from the fact ledger. Pure.

  `allowed/2` gives the commands with their valid targets. `commands/2`
  gives every command that the actor can name.
  """

  alias TalesForge.Game.Ledger.Facts

  @doc """
  The commands `actor` can use now, each with its valid targets: only things
  the actor perceives and can act on. #916 offers them as autocomplete.
  """
  @spec allowed([Facts.row()], String.t()) :: [Facts.allowed()]
  def allowed(rows, actor) do
    seen = Facts.perceived(rows, actor)
    answer = if open_offer(rows, actor), do: ["/accept", "/decline"], else: []
    verbs = seen_verbs(rows, actor, seen) ++ [verb("/offer", wares(rows, actor))]
    Enum.reject(verbs, &is_nil/1) ++ Enum.map(answer, &%{verb: &1, targets: []})
  end

  defp seen_verbs(rows, actor, seen) do
    carried = Enum.map(Facts.inventory(rows, actor), & &1.name)
    people = Enum.map(seen.people, &Facts.name(rows, &1))

    [
      verb("/look", []),
      verb("/pick up", Enum.map(seen.ground, &Facts.name(rows, &1))),
      verb("/buy", buy_targets(rows, actor, seen.people)),
      verb("/sell", sell_targets(rows, actor, seen.people)),
      verb("/drop", carried),
      verb("/give", give_targets({rows, actor}, {carried, people}))
    ]
  end

  defp wares(rows, actor), do: Enum.map(Facts.wares(rows, actor), & &1.item)

  defp verb("/look", targets), do: %{verb: "/look", targets: targets}
  defp verb(_verb, []), do: nil
  defp verb(verb, targets), do: %{verb: verb, targets: targets}

  # The targets of /give: each carried item to each present person, and
  # "1 copper" to each present person when the actor has coin.
  defp give_targets({rows, actor}, {carried, people}) do
    coins = if Facts.purse(rows, actor) > 0, do: ["1 copper"], else: []
    for what <- carried ++ coins, person <- people, do: "#{what} to #{person}"
  end

  @doc """
  Every command that `actor` can name, for Jev to pick from (#915). The list
  also holds commands that the engine refuses, so the engine decides and
  Jev only reads the words. `/accept` and `/decline` are in it only while
  an offer to `actor` is open (the two-step rule).
  """
  @spec commands([Facts.row()], String.t()) :: [String.t()]
  def commands(rows, actor) do
    items = Enum.map(Facts.items(rows), &Facts.name(rows, &1))
    people = for id <- Facts.people(rows), id != actor, do: word(rows, id)
    answer = if open_offer(rows, actor), do: ["/accept", "/decline"], else: []

    [["/look"], named(items, people), trade_named(items, people), answer]
    |> Enum.concat()
  end

  defp named(items, people) do
    Enum.map(items, &"/pick up #{&1}") ++
      Enum.map(items, &"/drop #{&1}") ++
      Enum.map(items, &"/offer #{&1}") ++
      for(item <- items, person <- people, do: "/give #{item} to #{person}") ++
      Enum.map(people, &"/give 1 copper to #{&1}")
  end

  defp trade_named(items, people) do
    for(item <- items, npc <- people, do: "/buy #{item} from #{npc}") ++
      for(item <- items, npc <- people, do: "/sell #{item} to #{npc}")
  end

  # The targets of /buy: "stew from brenna" for each item a perceived person
  # has in stock, sells, and the actor can pay for.
  defp buy_targets(rows, actor, people) do
    for npc <- people,
        %{id: item, name: name} <- Facts.inventory(rows, npc),
        price = Facts.price(rows, npc, item),
        price != nil and Facts.purse(rows, actor) >= price,
        do: "#{name} from #{word(rows, npc)}"
  end

  # The targets of /sell: "axe to brenna" for each carried item a perceived
  # person buys and can pay for.
  defp sell_targets(rows, actor, people) do
    for %{id: item, name: name} <- Facts.inventory(rows, actor),
        npc <- people,
        Facts.buys?(rows, npc, item),
        price = Facts.sale_price(rows, npc, item),
        is_integer(price) and price > 0 and Facts.purse(rows, npc) >= price,
        do: "#{name} to #{word(rows, npc)}"
  end

  # A person as a command names it: the name in lower case. A live person id
  # is a uuid, which no player types (`Facts.resolve/3` reads both).
  defp word(rows, id), do: String.downcase(Facts.name(rows, id))

  @doc """
  The open offer to `listener`, or nil. An offer with no listener is open
  to everyone but its seller. An offer is open until an `offer` fact closes
  it or a newer offer to the same listener replaces it.
  """
  @spec open_offer([Facts.row()], String.t()) :: Facts.offer() | nil
  def open_offer(rows, listener) do
    offers =
      Enum.filter(Facts.facts(rows, "offer"), &(&1["to"] == listener or is_nil(&1["to"])))
      |> Enum.reject(&(&1["seller"] == listener and is_nil(&1["to"])))

    case List.last(offers) do
      %{"open" => false} -> nil
      nil -> nil
      offer -> offer(offer)
    end
  end

  defp offer(offer) do
    %{
      seller: offer["seller"],
      to: offer["to"],
      item: offer["item"],
      quantity: Map.get(offer, "quantity", 1),
      copper: offer["copper"]
    }
  end
end
