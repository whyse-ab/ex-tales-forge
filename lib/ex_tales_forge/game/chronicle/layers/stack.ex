defmodule TalesForge.Game.Chronicle.Layers.Stack do
  @moduledoc """
  The layers of allowed commands, in priority order (#899): base, place,
  visible things and NPCs, then state layers from facts. The verbs come from
  the grammars of the command modules (`TalesForge.Game.Chronicle.Commands`). `Layers.merge/1`
  merges them. Players and NPCs use the same stack.
  """

  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Containers.Take
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Layers
  alias TalesForge.Game.Chronicle.Layers.Places
  alias TalesForge.Game.Chronicle.Objects
  alias TalesForge.Game.Chronicle.Offers

  @doc "The layers of the commands `actor` can use now, for the player `character`."
  @spec of([Facts.row()], String.t(), String.t() | nil) :: [Layers.layer()]
  def of(rows, actor, character) do
    character = character || actor
    seen = Facts.perceived(rows, actor)

    [
      %{
        mode: :add,
        commands:
          Layers.verb(Commands.Look) ++
            Layers.verb(Commands.Leads) ++ Layers.verb(Commands.Skills)
      },
      %{mode: :add, commands: Places.go_verbs(rows, actor)},
      %{mode: :add, commands: seen_verbs(rows, actor, seen) ++ say_verb(seen)},
      %{mode: :add, commands: open_offer_verbs(rows, actor)},
      %{
        mode: :add,
        commands: for(verb <- Objects.verbs(rows, actor), do: %{verb: verb, targets: []})
      },
      %{mode: :remove, commands: Layers.Hooks.offered(rows, actor, character)}
    ]
  end

  defp open_offer_verbs(rows, actor),
    do:
      if(Offers.open(rows, actor),
        do: Layers.verb(Commands.Accept) ++ Layers.verb(Commands.Decline),
        else: []
      )

  defp seen_verbs(rows, actor, seen) do
    carried = Enum.map(Facts.inventory(rows, actor), & &1.name)
    people = Enum.map(seen.people, &Facts.name(rows, &1))

    Layers.verb(Commands.PickUp, pick_up_targets(rows, actor, seen.items)) ++
      Layers.verb(Commands.Buy, buy_targets(rows, actor, seen.people)) ++
      Layers.verb(Commands.Sell, sell_targets(rows, actor, seen.people)) ++
      Layers.verb(Commands.Drop, carried) ++
      Layers.verb(Commands.Give, give_targets({rows, actor}, {carried, people})) ++
      Layers.verb(Commands.Offer, items_for_sale(rows, actor)) ++
      Layers.Hooks.visible(rows, actor, seen.people)
  end

  # The targets of /pick up: each seen item that `actor` can take, so not a
  # seller's stock and not what another person carries (#997).
  defp pick_up_targets(rows, actor, items) do
    for item <- items,
        Take.owner(rows, actor, Take.takeable(rows, actor, item)) == nil,
        do: Facts.name(rows, item)
  end

  # `/say` while a person is here (#964). The words are free text, so the
  # chip is the verb only.
  defp say_verb(%{people: []}), do: []
  defp say_verb(_seen), do: [%{verb: Commands.Say.grammar().verb, targets: []}]

  defp items_for_sale(rows, actor), do: Enum.map(Facts.items_for_sale(rows, actor), & &1.item)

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
        %{id: item, name: name} <- Facts.stock(rows, npc),
        price = Facts.price(rows, npc, item),
        price != nil and Facts.purse(rows, actor) >= price,
        do: "#{name} from #{Facts.word(rows, npc)}"
  end

  # The targets of /sell: "axe to brenna" for each carried item a perceived
  # person buys and can pay for.
  defp sell_targets(rows, actor, people) do
    for %{id: item, name: name} <- Facts.inventory(rows, actor),
        npc <- people,
        Facts.buys?(rows, npc, item),
        price = Facts.sale_price(rows, npc, item),
        is_integer(price) and price > 0 and Facts.purse(rows, npc) >= price,
        do: "#{name} to #{Facts.word(rows, npc)}"
  end
end
