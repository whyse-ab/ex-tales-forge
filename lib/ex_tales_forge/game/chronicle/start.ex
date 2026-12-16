defmodule TalesForge.Game.Chronicle.Start do
  @moduledoc """
  Issue #922 (decision 0025): the starting facts of a session's chronicle,
  built from its characters, and the engine-charged spend.

  The starting facts hold, for each character: the person and its place,
  its purse in copper, its skills and stats (one `skills` fact, #980), and
  its goods with their quantities. A player
  character's goods are its inventory (the shared basics and the class kit,
  `TalesForge.Characters.Creation.Kit`). An NPC's goods are its stock, with
  a `price` fact for each stock price and a `buys` fact when its definition
  lists what it buys (`Characters.Roster`, `Characters.Seeding`). Chronicle ids
  are the character ids (decision 0027).

  A `started` fact marks a chronicle that `TalesForge.Game.Instance` built this
  way. Only such a chronicle gets the facts of a character that joins later.

  Since #947 the starting facts also hold the places of the world: one
  `place` fact for each place, and one `features` fact (`Places.facts/1`).
  `/go` reads them back as a world map.

  Since #990 a seller's stock is booked in the seller's stock container, not
  with the seller (`Start.Containers`). Since #997 each place gets the
  containers that its world data in `priv/` authors (`Start.Rooms`).
  """

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Skills
  alias TalesForge.Game.Chronicle.Start.Containers
  alias TalesForge.Game.Chronicle.Start.Hooks
  alias TalesForge.Game.Chronicle.Start.Places
  alias TalesForge.Game.Chronicle.Start.Rooms
  alias TalesForge.Repo
  alias TalesForge.World.Coins

  @typedoc "A character row as the starting facts read it."
  @type character :: %{
          optional(:skills) => map() | nil,
          optional(:stats) => struct() | nil,
          id: String.t(),
          name: String.t() | nil,
          location_id: String.t() | nil,
          definition: map() | nil
        }

  @doc """
  The starting facts of `session_id` for the characters that `rows` does
  not know yet: all of them, with a `started` fact, when the chronicle is
  empty; the new ones when the chronicle has a `started` fact; none otherwise
  (a chronicle that tests seeded).
  """
  @spec facts(Ecto.UUID.t(), [Facts.row()]) :: [map()]
  def facts(session_id, rows) do
    started? = Facts.facts(rows, "started") != []

    cond do
      rows == [] ->
        scene(Places.facts(session_id), characters(session_id))

      started? ->
        known = Facts.people(rows)
        session_id |> characters() |> Enum.reject(&(&1.id in known)) |> people(rows, rows)

      true ->
        []
    end
  end

  @doc """
  The facts of a new chronicle: the `started` fact, the `places` facts
  (`Places.of/1`) and the facts of each of `characters`.
  """
  @spec scene([map()], [character()]) :: [map()]
  def scene(places, characters) do
    room = Rooms.facts(places)
    [%{"fact" => "started"} | places] ++ room ++ people(characters, [], room)
  end

  # The facts of `characters`, with no hook that `rows` has already.
  defp people(characters, rows, booked) do
    characters |> Enum.flat_map(&facts_of(&1, booked)) |> Hooks.once(rows)
  end

  defp characters(session_id) do
    Repo.all(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id,
        order_by: [asc: c.slug],
        select: %{
          id: c.id,
          name: c.name,
          location_id: c.location_id,
          definition: c.definition,
          skills: c.skills,
          stats: c.stats
        }
    )
  end

  @doc "The starting facts of one character."
  @spec facts_of(character(), [map()]) :: [map()]
  def facts_of(character, booked \\ []) do
    id = character.id
    values = values()
    definition = character.definition || %{}

    goods =
      definition
      |> starting_goods()
      |> Enum.map(&goods(&1, values))
      |> Enum.filter(&(&1.quantity > 0))

    {stock, holder} = Containers.stock(character, booked)

    [
      %{"fact" => "thing", "id" => id, "name" => character.name || id, "kind" => "person"},
      %{"fact" => "at", "thing" => id, "place" => character.location_id},
      %{
        "fact" => "purse",
        "who" => id,
        "copper" => Coins.coin_total_copper(definition["coins"] || %{})
      },
      Skills.fact(character)
    ] ++
      stock ++
      Enum.flat_map(goods, &item_facts({id, holder}, &1)) ++
      trade_facts(character, goods)
  end

  @doc """
  The definition key that holds a character's starting goods: "stock" when
  the definition has a stock list (a pack NPC), else "inventory".
  """
  @spec goods_key(map()) :: String.t()
  def goods_key(%{"stock" => stock}) when is_list(stock), do: "stock"
  def goods_key(_definition), do: "inventory"

  defp starting_goods(definition), do: definition[goods_key(definition)] || []

  # The catalogue value of each item, for a sale of an item with no stock price.
  defp values, do: Map.new(Characters.item_catalogue(), &{&1["id"], &1["copper_value"]})

  defp goods(item, values) do
    raw = if is_struct(item), do: Map.from_struct(item), else: item
    item = Map.new(raw, fn {k, v} -> {to_string(k), v} end)

    %{
      id: item["id"],
      name: item["name"] || item["id"],
      quantity: item["quantity"] || 1,
      price: item["price_copper"],
      value: item["copper_value"] || values[item["id"]]
    }
  end

  defp item_facts({who, holder}, goods) do
    thing =
      %{"fact" => "thing", "id" => goods.id, "name" => goods.name, "kind" => "item"}
      |> then(&if goods.value, do: Map.put(&1, "copper_value", goods.value), else: &1)

    [
      thing,
      %{"fact" => "at", "thing" => goods.id, "place" => holder, "quantity" => goods.quantity}
    ] ++
      if goods.price,
        do: [
          %{"fact" => "price", "seller" => who, "item" => goods.id, "copper" => goods.price}
        ],
        else: []
  end

  # A character's trade rules and hooks from its definition: what it buys,
  # what it serves, and the hooks it knows (#899). The definition decides,
  # not who controls the character: a player definition has no `buys`, `serves` or `hooks`.
  defp trade_facts(character, goods) do
    definition = character.definition || %{}

    buys =
      case definition["buys"] do
        list when is_list(list) -> [%{"fact" => "buys", "buyer" => character.id, "items" => list}]
        _any -> []
      end

    served =
      for id <- definition["serves"] || [],
          Enum.any?(goods, &(&1.id == id)),
          do: %{"fact" => "served", "seller" => character.id, "item" => id}

    buys ++ served ++ Hooks.facts(character.id, definition["hooks"])
  end
end
