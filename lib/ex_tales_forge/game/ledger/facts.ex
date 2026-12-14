defmodule TalesForge.Game.Ledger.Facts do
  @moduledoc """
  Spike #914 and #915 (decision 0025): the pure reads of the fact ledger
  rows of `TalesForge.Game.Ledger`. Inventory, purse, the game time tick and
  what a character perceives come from the facts here. Nothing here writes.
  """

  @typedoc "A ledger row: `kind` is `ledger.fact` or `ledger.refusal`, `tick` its game time tick."
  @type row :: %{kind: String.t(), tick: integer(), actor: String.t() | nil, payload: map()}

  @typedoc "One verb a character can use now, with its valid targets as command text."
  @type allowed :: %{verb: String.t(), targets: [String.t()]}

  @fact "ledger.fact"

  @doc "The game time tick: the tick of the last row, 0 for an empty ledger."
  @spec tick([row()]) :: integer()
  def tick([]), do: 0
  def tick(rows), do: List.last(rows).tick

  @doc "The ids of the items `who` carries, in ledger order."
  @spec inventory([row()], String.t()) :: [String.t()]
  def inventory(rows, who), do: for(id <- items(rows), place(rows, id) == who, do: id)

  @doc "The copper in the purse of `who`: the last `purse` fact, 0 when there is none."
  @spec purse([row()], String.t()) :: integer()
  def purse(rows, who) do
    rows
    |> facts("purse")
    |> Enum.filter(&(&1["who"] == who))
    |> List.last(%{"copper" => 0})
    |> Map.fetch!("copper")
  end

  @doc """
  The commands `actor` can use now, each with its valid targets: only things
  the actor perceives and can act on. #916 offers them as autocomplete.
  """
  @spec allowed([row()], String.t()) :: [allowed()]
  def allowed(rows, actor) do
    seen = perceived(rows, actor)

    [
      %{verb: "/look", targets: []},
      %{verb: "/pick up", targets: Enum.map(seen.ground, &name(rows, &1))},
      %{verb: "/buy", targets: buy_targets(rows, actor, seen.people)},
      %{verb: "/offer", targets: Enum.map(wares(rows, actor), & &1.item)}
    ]
    |> Enum.reject(&(&1.verb != "/look" and &1.targets == []))
  end

  @doc """
  Every command that `actor` can name, for Jev to pick from (#915). The list
  also holds commands that the engine refuses, so the engine decides and
  Jev only reads the words.
  """
  @spec commands([row()], String.t()) :: [String.t()]
  def commands(rows, actor) do
    items = Enum.map(items(rows), &name(rows, &1))
    people = for {id, %{"kind" => "person"}} <- things(rows), id != actor, do: id

    ["/look"] ++
      Enum.map(items, &"/pick up #{&1}") ++
      for(item <- items, npc <- people, do: "/buy #{item} from #{npc}") ++
      Enum.map(items, &"/offer #{&1}")
  end

  @doc "The items `seller` has in stock and sells, with the price of each: the seller's allowed moves."
  @spec wares([row()], String.t()) :: [%{item: String.t(), copper: integer()}]
  def wares(rows, seller) do
    for item <- inventory(rows, seller),
        price = price(rows, seller, item),
        price != nil,
        do: %{item: name(rows, item), copper: price}
  end

  @doc "What `actor` perceives, by name: the items on the ground and the other people at its place."
  @spec perceives([row()], String.t()) :: %{items: [String.t()], people: [String.t()]}
  def perceives(rows, actor) do
    seen = perceived(rows, actor)

    %{
      items: Enum.map(seen.ground, &name(rows, &1)),
      people: Enum.map(seen.people, &name(rows, &1))
    }
  end

  @doc "The name of the thing `id`, or the id when the ledger has no name for it."
  @spec name([row()], String.t()) :: String.t()
  def name(rows, id) do
    case List.keyfind(things(rows), id, 0) do
      {_, %{"name" => name}} -> name
      nil -> id
    end
  end

  @doc "What `actor` perceives, by id: the items on the ground at its place (`ground`) and the other people at its place (`people`)."
  @spec perceived([row()], String.t()) :: %{ground: [String.t()], people: [String.t()]}
  def perceived(rows, actor) do
    here = place(rows, actor)
    things = things(rows)

    %{
      ground: for({id, %{"kind" => "item"}} <- things, ground?(rows, id, here), do: id),
      people:
        for(
          {id, %{"kind" => "person"}} <- things,
          id != actor and place(rows, id) == here,
          do: id
        )
    }
  end

  # An item lies on the ground at `here`.
  defp ground?(rows, id, here) do
    case last_at(rows, id) do
      %{"place" => "ground", "in" => ^here} -> true
      _ -> false
    end
  end

  # The things the ledger knows, by id, in the order they were added.
  defp things(rows),
    do: rows |> facts("thing") |> Enum.map(&{&1["id"], &1}) |> Enum.uniq_by(&elem(&1, 0))

  defp items(rows), do: for({id, %{"kind" => "item"}} <- things(rows), do: id)

  defp last_at(rows, thing) do
    rows |> facts("at") |> Enum.filter(&(&1["thing"] == thing)) |> List.last()
  end

  # Where a thing is now: the place of its last `at` fact, nil when it has none.
  defp place(rows, thing), do: (last_at(rows, thing) || %{}) |> Map.get("place")

  @doc "The ids of the items that `npc` has a price for."
  @spec sold([row()], String.t()) :: [String.t()]
  def sold(rows, npc),
    do: for(%{"seller" => ^npc, "item" => item} <- facts(rows, "price"), do: item)

  @doc "The price `npc` asks for `item`, or nil when `npc` does not sell it."
  @spec price([row()], String.t(), String.t()) :: integer() | nil
  def price(rows, npc, item) do
    rows
    |> facts("price")
    |> Enum.filter(&(&1["seller"] == npc and &1["item"] == item))
    |> List.last(%{})
    |> Map.get("copper")
  end

  @doc "True when the buyer of `item` from `npc` eats or drinks it on the spot."
  @spec served?([row()], String.t(), String.t()) :: boolean()
  def served?(rows, npc, item),
    do: Enum.any?(facts(rows, "served"), &(&1["seller"] == npc and &1["item"] == item))

  @doc "The id in `ids` whose name or id is `word`, or nil. Only these ids resolve."
  @spec resolve([row()], [String.t()], String.t()) :: String.t() | nil
  def resolve(rows, ids, word) do
    Enum.find(ids, fn id -> word in [id, String.downcase(name(rows, id))] end)
  end

  defp facts(rows, fact) do
    for %{kind: @fact, payload: %{"fact" => ^fact} = payload} <- rows, do: payload
  end

  # The targets of /buy: "stew from brenna" for each item a perceived person
  # has in stock, sells, and the actor can pay for.
  defp buy_targets(rows, actor, people) do
    for npc <- people,
        item <- inventory(rows, npc),
        price = price(rows, npc, item),
        price != nil and purse(rows, actor) >= price,
        do: "#{name(rows, item)} from #{npc}"
  end
end
