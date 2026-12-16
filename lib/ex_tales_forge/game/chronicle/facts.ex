defmodule TalesForge.Game.Chronicle.Facts do
  @moduledoc """
  Decision 0025 (#914, #915, #922, #920): the pure reads of the fact
  chronicle rows of `TalesForge.Game.Chronicle`. Inventory, purse, the game time
  tick, open offers and what a character perceives come from the facts
  here. Nothing here writes.

  A stack is the quantity of one item at one holder. The quantity is stored
  on the `at` fact, so one item id can have stacks at many holders.

  Since #990 every item is in exactly one place in an object tree: a room
  (on its ground), a container, a person, or `"gone"`. The `at` fact holds
  that one holder in `"place"`.
  """

  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.World.Prices

  @typedoc "A chronicle row: `kind` is `chronicle.fact` or `chronicle.refusal`, `tick` its game time tick."
  @type row :: %{kind: String.t(), tick: integer(), actor: String.t() | nil, payload: map()}

  @typedoc "One verb a character can use now, with its valid targets as command text."
  @type allowed :: %{verb: String.t(), targets: [String.t()]}

  @typedoc "A stack in an inventory: the item id, its name and its quantity."
  @type stack :: %{id: String.t(), name: String.t(), quantity: pos_integer()}

  @typedoc "An open offer: `seller` offers `quantity` of `item` to `to`, at `copper` for all of them."
  @type offer :: %{
          seller: String.t(),
          to: String.t() | nil,
          item: String.t(),
          quantity: pos_integer(),
          copper: integer()
        }

  @doc "The game time tick: the tick of the last row, 0 for an empty chronicle."
  @spec tick([row()]) :: integer()
  def tick([]), do: 0
  def tick(rows), do: List.last(rows).tick

  @doc "The items `who` carries, with their quantities, in chronicle order."
  @spec inventory([row()], String.t()) :: [stack()]
  def inventory(rows, who) do
    stacks = stacks(rows)
    for id <- items(rows), q = Map.get(stacks, {id, who}, 0), q > 0, do: stack(rows, id, q)
  end

  @doc "The items on the ground of the room `place`, with their quantities, in chronicle order. A container on the ground is not an item here."
  @spec ground([row()], String.t() | nil) :: [stack()]
  def ground(rows, place),
    do: for(s <- Containers.contents(rows, place), s.id in items(rows), do: s)

  @doc "How many of `item` are at `holder`: a room id, a container id, a person id or `\"gone\"`."
  @spec quantity([row()], String.t(), String.t() | nil) :: non_neg_integer()
  def quantity(rows, item, holder), do: Map.get(stacks(rows), {item, holder}, 0)

  @doc "The items in the stock container of the seller `seller`, with their quantities, in chronicle order. This is the one stock read."
  @spec stock([row()], String.t()) :: [stack()]
  def stock(rows, seller) do
    container = Containers.stock_container(rows, seller)
    for s <- Containers.contents(rows, container), s.id in items(rows), do: s
  end

  @doc """
  The holder that the stock of `seller` moves from and to: its stock
  container. A seller with no stock container holds its stock itself, so
  the holder is `seller`. This is the one stock holder.
  """
  @spec stock_holder([row()], String.t()) :: String.t()
  def stock_holder(rows, seller), do: Containers.stock_container(rows, seller) || seller

  @doc "The copper in the purse of `who`: the last `purse` fact, 0 when there is none."
  @spec purse([row()], String.t()) :: integer()
  def purse(rows, who) do
    rows
    |> facts("purse")
    |> Enum.filter(&(&1["who"] == who))
    |> List.last(%{"copper" => 0})
    |> Map.fetch!("copper")
  end

  @doc "The purse of `who`, shown as gold, silver and copper."
  @spec coins([row()], String.t()) :: String.t()
  def coins(rows, who), do: Prices.money(purse(rows, who))

  @doc "The items `seller` has in stock and sells, with the price of each: the seller's allowed moves."
  @spec wares([row()], String.t()) :: [%{item: String.t(), copper: integer()}]
  def wares(rows, seller) do
    for %{id: item, name: name} <- stock(rows, seller),
        price = price(rows, seller, item),
        price != nil,
        do: %{item: name, copper: price}
  end

  @doc """
  What `actor` perceives, by name: the visible items and the visible
  containers (`items`), and the other people at its place (`people`).
  """
  @spec perceives([row()], String.t()) :: %{items: [String.t()], people: [String.t()]}
  def perceives(rows, actor) do
    seen = perceived(rows, actor)

    %{
      items: Enum.map(seen.items ++ seen.containers, &name(rows, &1)),
      people: Enum.map(seen.people, &name(rows, &1))
    }
  end

  @doc "The name of the thing `id`, or the id when the chronicle has no name for it."
  @spec name([row()], String.t()) :: String.t()
  def name(rows, id) do
    case List.keyfind(things(rows), id, 0) do
      {_, %{"name" => name}} -> name
      nil -> id
    end
  end

  @doc """
  A person as a command names it: the name in lower case. A live person id
  is a uuid, which no player types (`resolve/3` reads both).
  """
  @spec word([row()], String.t()) :: String.t()
  def word(rows, id), do: String.downcase(name(rows, id))

  @doc "The place of the person `id`, or nil."
  @spec place([row()], String.t()) :: String.t() | nil
  defdelegate place(rows, id), to: Containers, as: :holder

  @doc """
  What `actor` perceives, by id, from the object tree: the visible items
  (`items`), the visible containers (`containers`), and the other people at
  its place (`people`).

  The visible things are the things and containers in the room, the
  contents of open containers in the room (and in open containers carried by
  people here), recursively. Nothing inside a closed container is visible.
  A hidden container is visible only after it is revealed to `actor` (#1009).
  """
  @spec perceived([row()], String.t()) :: %{
          items: [String.t()],
          containers: [String.t()],
          people: [String.t()]
        }
  defdelegate perceived(rows, actor), to: Containers, as: :visible

  @doc """
  The places of the chronicle as a world map for the movement and travel rules
  (#947): `%{"locations" => %{id => place}, "features" => features}`.
  """
  @spec world([row()]) :: map()
  def world(rows) do
    locations =
      rows
      |> facts("place")
      |> Map.new(&{&1["id"], Map.delete(&1, "fact")})

    features = rows |> facts("features") |> List.last(%{}) |> Map.get("features", [])
    %{"locations" => locations, "features" => features}
  end

  @doc "The ids of the people the chronicle knows."
  @spec people([row()]) :: [String.t()]
  def people(rows), do: for({id, %{"kind" => "person"}} <- things(rows), do: id)

  @doc false
  @spec things([row()]) :: [{String.t(), map()}]
  defdelegate things(rows), to: Containers

  @doc false
  @spec items([row()]) :: [String.t()]
  def items(rows), do: for({id, %{"kind" => "item"}} <- things(rows), do: id)

  defp stack(rows, id, quantity), do: %{id: id, name: name(rows, id), quantity: quantity}

  # The stacks `%{{thing, holder} => quantity}` (`Containers.stacks/1`).
  defp stacks(rows), do: Containers.stacks(rows)

  @doc "The ids of the items that `npc` has a price for."
  @spec sold([row()], String.t()) :: [String.t()]
  def sold(rows, npc),
    do: for(%{"seller" => ^npc, "item" => item} <- facts(rows, "price"), uniq: true, do: item)

  @doc "The price `npc` asks for `item`, or nil when `npc` does not sell it."
  @spec price([row()], String.t(), String.t()) :: integer() | nil
  def price(rows, npc, item) do
    rows
    |> facts("price")
    |> Enum.filter(&(&1["seller"] == npc and &1["item"] == item))
    |> List.last(%{})
    |> Map.get("copper")
  end

  @doc "The value of `item` in copper, or nil when the chronicle has none."
  @spec value([row()], String.t()) :: integer() | nil
  def value(rows, item) do
    case List.keyfind(things(rows), item, 0) do
      {_, %{"copper_value" => value}} -> value
      _none -> nil
    end
  end

  @doc """
  The price `npc` pays for one `item` when someone sells it: the price in
  `npc`'s stock, else the item's value, as today's sale does. Nil when
  there is no price.
  """
  @spec sale_price([row()], String.t(), String.t()) :: integer() | nil
  def sale_price(rows, npc, item) do
    case price(rows, npc, item) do
      price when is_integer(price) and price > 0 -> price
      _none -> value(rows, item)
    end
  end

  @doc "True when `npc` buys `item`: its `buys` fact lists the item, or `npc` has no `buys` fact and buys any item."
  @spec buys?([row()], String.t(), String.t()) :: boolean()
  def buys?(rows, npc, item) do
    case rows |> facts("buys") |> Enum.filter(&(&1["buyer"] == npc)) |> List.last() do
      nil -> true
      %{"items" => items} -> item in items
    end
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

  @doc false
  @spec facts([row()], String.t()) :: [map()]
  defdelegate facts(rows, fact), to: Containers
end
