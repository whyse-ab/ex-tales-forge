defmodule TalesForge.Game.Ledger.Layers.Stack do
  @moduledoc """
  The layers of allowed commands, in priority order (#899): base, place,
  visible things and NPCs, then state layers from facts. `Layers.merge/1`
  merges them. Players and NPCs use the same stack.
  """

  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Ledger.Layers

  @doc "The layers of the commands `actor` can use now, for the player `character`."
  @spec of([Facts.row()], String.t(), String.t() | nil) :: [Layers.layer()]
  def of(rows, actor, character) do
    character = character || actor
    seen = Facts.perceived(rows, actor)

    [
      %{mode: :add, commands: Layers.verb("/look") ++ Layers.verb("/leads")},
      %{mode: :add, commands: []},
      %{mode: :add, commands: seen_verbs(rows, actor, seen)},
      %{mode: :add, commands: open_offer_verbs(rows, actor)},
      %{mode: :remove, commands: Layers.Hooks.offered(rows, actor, character)}
    ]
  end

  defp open_offer_verbs(rows, actor),
    do:
      if(open_offer(rows, actor),
        do: Layers.verb("/accept") ++ Layers.verb("/decline"),
        else: []
      )

  defp seen_verbs(rows, actor, seen) do
    carried = Enum.map(Facts.inventory(rows, actor), & &1.name)
    people = Enum.map(seen.people, &Facts.name(rows, &1))

    Layers.verb("/pick up", Enum.map(seen.ground, &Facts.name(rows, &1))) ++
      Layers.verb("/buy", buy_targets(rows, actor, seen.people)) ++
      Layers.verb("/sell", sell_targets(rows, actor, seen.people)) ++
      Layers.verb("/drop", carried) ++
      Layers.verb("/give", give_targets({rows, actor}, {carried, people})) ++
      Layers.verb("/offer", wares(rows, actor)) ++
      Layers.Hooks.visible(rows, actor, seen.people)
  end

  defp wares(rows, actor), do: Enum.map(Facts.wares(rows, actor), & &1.item)

  # The targets of /give: each carried item to each present person, and
  # "1 copper" to each present person when the actor has coin.
  defp give_targets({rows, actor}, {carried, people}) do
    coins = if Facts.purse(rows, actor) > 0, do: ["1 copper"], else: []
    for what <- carried ++ coins, person <- people, do: "#{what} to #{person}"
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

  defp word(rows, id), do: String.downcase(Facts.name(rows, id))

  defp open_offer(rows, listener) do
    offers =
      rows
      |> Facts.facts("offer")
      |> Enum.filter(&(&1["to"] == listener or is_nil(&1["to"])))
      |> Enum.reject(&(&1["seller"] == listener and is_nil(&1["to"])))

    case List.last(offers) do
      nil -> false
      %{"open" => false} -> false
      _offer -> true
    end
  end
end
