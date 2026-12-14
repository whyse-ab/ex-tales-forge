defmodule TalesForge.Game.Trade.Trade do
  @moduledoc """
  One trade between two characters (Fredrik's rule, 2026-10-18): the
  `giver` hands over `item` and the `receiver` pays `price` (copper, for
  the whole quantity) for it. A sale is item for coins, and a purchase is
  the same trade seen from the other side; a player character and an NPC
  are both `TalesForge.Characters.GameCharacter`s, so either can be either side.

  `execute/1` is the one decision: both sides accept, the giver has the
  item and the receiver the coins, or it is `{:error, reason}` and nothing
  moved. Then the item and the coins change places: nothing is made or
  lost. It is pure; the caller saves both parties in one transaction (the
  turn's, `TalesForge.Game.Records.Persist`).

  A character's `runtime` sets how it trades: `"refuses_trade"` (a
  reason) refuses any trade; `"buys"` (item ids) is all it buys;
  `"lends"` (words, such as "mug") names what it only lends with what it
  serves, never for sale; `"serves"` (item ids) is what it serves to be
  eaten or drunk on the spot, so the receiver pays and carries nothing
  away. A character without them accepts any trade it can make.

      iex> alias TalesForge.Game.Trade.Trade
      iex> brenna = %TalesForge.Characters.GameCharacter{name: "Brenna Holt", coins: %{"gold" => 2},
      ...>   inventory: [%{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2, "quantity" => 72}],
      ...>   runtime: %{"serves" => ["ale_mug"], "lends" => ["mug"], "buys" => []}}
      iex> aric = %TalesForge.Characters.GameCharacter{name: "Aric", coins: %{"silver" => 1}, inventory: []}
      iex> {:ok, trade} = Trade.execute(%Trade{giver: brenna, receiver: aric, price: 2,
      ...>   item: %{"id" => "ale_mug", "name" => "Ale", "quantity" => 1}})
      iex> {trade.giver.coins, hd(trade.giver.inventory)["quantity"], trade.receiver.coins, trade.receiver.inventory}
      {%{"gold" => 2, "copper" => 2}, 71, %{"copper" => 8}, []}
      iex> Trade.execute(%Trade{giver: aric, receiver: brenna, price: 2,
      ...>   item: %{"id" => "ale_mug", "name" => "Ale", "quantity" => 1}})
      {:error, "The mug is Brenna Holt's, lent with the drink; it is not for sale."}
  """

  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Items.Goods
  alias TalesForge.World.Prices

  @enforce_keys [:giver, :receiver, :item, :price]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          giver: GameCharacter.t(),
          receiver: GameCharacter.t(),
          item: %{required(String.t()) => term()},
          price: integer()
        }

  @doc "The trade done, or `{:error, reason}` with nothing moved."
  @spec execute(t()) :: {:ok, t()} | {:error, String.t()}
  def execute(%__MODULE__{} = trade) do
    with :ok <- accepts(trade.giver, trade),
         :ok <- accepts(trade.receiver, trade),
         :ok <- priced(trade),
         :ok <- delivers(trade),
         :ok <- pays(trade),
         do: {:ok, exchange(trade)}
  end

  defp priced(%__MODULE__{price: price, item: item}) when price <= 0,
    do: {:error, "No price for #{name(item)}: nothing changed hands."}

  defp priced(%__MODULE__{}), do: :ok

  defp accepts(%GameCharacter{runtime: %{"refuses_trade" => reason}}, _trade)
       when is_binary(reason),
       do: {:error, reason}

  defp accepts(%GameCharacter{} = receiver, %__MODULE__{receiver: receiver, item: item}) do
    with :ok <- not_lent(receiver, item), do: buys(receiver, item)
  end

  defp accepts(%GameCharacter{}, %__MODULE__{}), do: :ok

  # A thing the receiver only lends (the inn's mug) is never bought back.
  defp not_lent(%GameCharacter{runtime: runtime, name: name}, %{"id" => id}) do
    case Enum.find(Map.get(runtime || %{}, "lends", []), &String.contains?(id, &1)) do
      nil -> :ok
      word -> {:error, "The #{word} is #{name}'s, lent with the drink; it is not for sale."}
    end
  end

  defp buys(%GameCharacter{runtime: %{"buys" => buys}} = receiver, %{"id" => id} = item)
       when is_list(buys) do
    if id in buys,
      do: :ok,
      else: {:error, "#{receiver.name} does not buy #{name(item)}."}
  end

  defp buys(%GameCharacter{}, _item), do: :ok

  defp delivers(%__MODULE__{giver: giver, item: %{"id" => id} = item}) do
    if Goods.item_quantity(giver.inventory, id) >= quantity(item),
      do: :ok,
      else: {:error, "#{giver.name} has no #{name(item)} to give."}
  end

  defp pays(%__MODULE__{receiver: receiver, price: price, item: item}) do
    if Prices.coin_total_copper(receiver.coins) >= price,
      do: :ok,
      else: {:error, "#{receiver.name} cannot pay #{price}c for #{name(item)}."}
  end

  # The item to the receiver, valued at the price paid; the coins to the
  # giver.
  defp exchange(%__MODULE__{giver: giver, receiver: receiver, item: item, price: price} = trade) do
    qty = quantity(item)
    moved = Map.merge(item, %{"quantity" => qty, "copper_value" => div(price, qty)})

    %{
      trade
      | giver: %{
          giver
          | inventory: Goods.remove_item(giver.inventory, item["id"], qty),
            coins: Prices.add_coins(giver.coins, price)
        },
        receiver: %{
          receiver
          | inventory: carried_away(giver, receiver.inventory, moved),
            coins: Prices.deduct_coins(receiver.coins, price)
        }
    }
  end

  # What the receiver carries away: nothing for a serving (eaten or drunk
  # where it is bought), else the item.
  defp carried_away(%GameCharacter{runtime: %{"serves" => served}} = giver, inventory, moved)
       when is_list(served) do
    if moved["id"] in served,
      do: inventory,
      else: carried_away(%{giver | runtime: %{}}, inventory, moved)
  end

  defp carried_away(%GameCharacter{}, inventory, moved), do: Goods.add_item(inventory, moved)

  defp quantity(item), do: max(1, item["quantity"] || 1)

  defp name(%{"name" => name}) when is_binary(name) and name != "", do: name
  defp name(%{"id" => id}), do: "'#{id}'"
end

defmodule TalesForge.Game.Trade.CounterOffer do
  @moduledoc """
  A trader's counter-offer on a sale, kept in the world's open offer: the
  trader is its `"receiver"` (she buys from the player, the giver). Accepting
  it sells the item to her at her price (`TalesForge.Game.Trade.Offer.answered/2`).
  """

  alias TalesForge.Characters.GameCharacter

  @doc "The trader of a stored offer: the buyer of a counter-offer on a sale, else the giver."
  @spec trader(map()) :: String.t() | nil
  def trader(stored), do: stored["receiver"] || stored["giver"]

  @doc "The buyer of a stored counter-offer on a sale, or nil."
  @spec buyer(map()) :: GameCharacter.t() | nil
  def buyer(%{"receiver" => slug} = stored) when is_binary(slug),
    do: %GameCharacter{slug: slug, name: stored["receiver_name"] || slug}

  def buyer(_stored), do: nil

  @doc "The stored offer with the buyer of a counter-offer on a sale."
  @spec put_buyer(map(), GameCharacter.t() | nil) :: map()
  def put_buyer(stored, %GameCharacter{slug: slug, name: name}),
    do: Map.merge(stored, %{"receiver" => slug, "receiver_name" => name})

  def put_buyer(stored, nil), do: stored

  @doc "The action that accepts a stored offer: a sale to its buyer, else a buy from its giver."
  @spec accepting(map()) :: {:buy | :sell, String.t()}
  def accepting(%{"receiver" => slug}) when is_binary(slug), do: {:sell, slug}
  def accepting(stored), do: {:buy, stored["giver"]}
end

defmodule TalesForge.Game.Trade.Offer do
  @moduledoc """
  A price a trader names for an item, before anyone accepts: the `giver`
  would hand over `item` for `price` copper (for the whole quantity). An
  offer moves nothing (`docs/design-trade-offers.md`). Asking a price ("How
  much for a mug of ale?") is an offer, never a purchase (dev lead's call
  on #470's retest, 2026-10-18); a purchase is the offer the `receiver`
  accepts, made the one `TalesForge.Game.Trade.Trade` to execute.

  `to_trade/2` makes the accepted offer that trade.

  An unclear buy ("I order a meal") is an offer with no `item` and the
  seller's matching stock as `options` (2-3, cheapest first). The player
  picks one, and the pick is the purchase. A plain yes that picks none is
  unclear: nothing moves and the seller asks which one
  (`TalesForge.Game.Intent.Clarify`).

  An offer of several items ("the stew and the bread", `items`) has the sum
  as its `price`; accepting it buys each item at its stock price, or none.
  "Stew or bread" is no bundle: it is the pick-one `options`.

  A session has at most one open offer, kept in its world state
  (`"open_offer"`, `to_world/1`). The player answers it on the next turn
  (`answered/2` makes an accept the purchase); it expires when answered,
  when the player leaves the place or the giver is gone (`expired?/2`),
  after 2 turns with no answer (`aged/1`), or when a new offer replaces it.

      iex> alias TalesForge.Game.Trade.Offer
      iex> brenna = %TalesForge.Characters.GameCharacter{name: "Brenna Holt"}
      iex> offer = %Offer{giver: brenna, item: %{"id" => "ale_mug", "name" => "Ale", "quantity" => 1}, price: 2}
      iex> Offer.text(offer)
      "Brenna Holt sells Ale for 2c"
      iex> Offer.text(%Offer{giver: brenna, item: nil, price: nil, options: [
      ...>   %{"item" => %{"id" => "stew", "name" => "Stew"}, "price" => 5},
      ...>   %{"item" => %{"id" => "bread", "name" => "Bread and Cheese"}, "price" => 3}]})
      "Brenna Holt has Stew for 5c, or Bread and Cheese for 3c"
  """

  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.Trade.Bundle
  alias TalesForge.Game.Trade.CounterOffer
  alias TalesForge.Game.Trade.Trade

  @enforce_keys [:giver, :item, :price]
  defstruct [
    :giver,
    :item,
    :price,
    receiver: nil,
    options: [],
    items: [],
    location_id: nil,
    age: 0
  ]

  @type option :: %{required(String.t()) => term()}

  @type t :: %__MODULE__{
          giver: GameCharacter.t(),
          receiver: GameCharacter.t() | nil,
          item: %{required(String.t()) => term()} | nil,
          price: non_neg_integer() | nil,
          options: [option()],
          items: [option()],
          location_id: String.t() | nil,
          age: non_neg_integer()
        }

  # Turns an open offer waits for an answer.
  @max_age 2
  @max_options 3

  # The kinds of goods and the item names (pack data) that are of the kind.
  # Jev gets each kind in stock as a target (`kinds/1`); the player's words
  # are Jev's to read, never the game's.
  @kinds [
    {"a meal", ~w(stew soup bread cheese pie porridge meal roast sausage)},
    {"a drink", ~w(ale beer wine mead cider)}
  ]

  @doc "The trade of the offer `receiver` accepts."
  @spec to_trade(t(), GameCharacter.t()) :: Trade.t()
  def to_trade(%__MODULE__{} = offer, %GameCharacter{} = receiver),
    do: %Trade{giver: offer.giver, receiver: receiver, item: offer.item, price: offer.price}

  @doc """
  `action` as the game plays it: Jev's `ask_price` (a price question) is a
  buy that only asks (`"ask"`), so the board makes the seller's offer and
  nothing moves. Any other action is unchanged.

      iex> alias TalesForge.Game.Actions.SingleAction
      iex> TalesForge.Game.Trade.Offer.asked(%SingleAction{action_type: :ask_price, target: "ale_mug"})
      %SingleAction{action_type: :buy, target: nil, parameters: %{"ask" => true, "item_id" => "ale_mug"}}

  The target is the item, so it becomes the `"item_id"`, and the seller is
  the one who has it in stock.
  """
  @spec asked(SingleAction.t()) :: SingleAction.t()
  def asked(%SingleAction{action_type: :ask_price, target: target} = action) do
    params =
      (action.parameters || %{})
      |> Map.put("ask", true)
      |> put_item(target)

    %{action | action_type: :buy, target: nil, parameters: params}
  end

  def asked(%SingleAction{} = action), do: action

  defp put_item(params, target) when is_binary(target), do: Map.put_new(params, "item_id", target)
  defp put_item(params, _target), do: params

  @doc "True when the buy `action` only asks the price (`asked/1`): it makes an offer, never a trade."
  @spec asks?(SingleAction.t()) :: boolean()
  def asks?(%SingleAction{action_type: :buy, parameters: %{"ask" => true}}), do: true
  def asks?(%SingleAction{}), do: false

  @doc "The offer as the GM quotes it."
  @spec text(t()) :: String.t()
  def text(%__MODULE__{giver: giver, items: [_ | _] = items, price: price}),
    do: Bundle.text(giver.name, items, price)

  def text(%__MODULE__{giver: giver, item: nil, options: options}),
    do: "#{giver.name} has #{Enum.map_join(options, ", or ", &priced/1)}"

  def text(%__MODULE__{receiver: %GameCharacter{} = buyer, item: item, price: price}),
    do: "#{buyer.name} buys #{name(item)} for #{price}c"

  def text(%__MODULE__{giver: giver, item: item, price: price}),
    do: "#{giver.name} sells #{name(item)} for #{price}c"

  defp priced(%{"item" => item, "price" => price}), do: "#{name(item)} for #{price}c"

  defp name(item), do: item["name"] || item["id"]

  @doc """
  The kinds of goods in `stock` with more than one item, each with its items
  (at most 3, cheapest first): what a player can ask for without naming an
  item ("a meal"). Jev gets them as targets; the words are its to read.

      iex> stock = [%{"id" => "stew", "name" => "Bowl of Stew", "price_copper" => 5},
      ...>   %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2},
      ...>   %{"id" => "bread", "name" => "Bread and Cheese", "price_copper" => 2}]
      iex> TalesForge.Game.Trade.Offer.kinds(stock) |> Enum.map(fn {kind, items} -> {kind, Enum.map(items, & &1["id"])} end)
      [{"a meal", ["bread", "stew"]}]
  """
  @spec kinds([map()]) :: [{String.t(), [map()]}]
  def kinds(stock) do
    for {kind, names} <- @kinds,
        items = of_kind(stock, names),
        length(items) > 1,
        do: {kind, items}
  end

  defp of_kind(stock, names) do
    stock
    |> Enum.filter(&(kind?(&1, names) and (&1["price_copper"] || 0) > 0))
    |> Enum.sort_by(& &1["price_copper"])
    |> Enum.take(@max_options)
  end

  defp kind?(item, names) do
    ~r/[a-z]+/
    |> Regex.scan(String.downcase(name(item)))
    |> List.flatten()
    |> Enum.any?(&(&1 in names))
  end

  @doc """
  `player_action` with an answer to the open offer of `world` made the
  purchase it accepts: a buy from the giver of the offer's item (or the
  picked option) at the offer's price. A pick or an accept counts as
  proposal plus acceptance; the trader still decides in code
  (`TalesForge.Game.Trade.Trade`). An accept that picks none of an unclear buy's
  options buys nothing (the turn clarifies first, `TalesForge.Game.Intent.Clarify`).
  Any other player action, or no offer open here, is unchanged.
  """
  @spec answered(PlayerAction.t(), map() | nil) :: PlayerAction.t()
  def answered(%PlayerAction{} = player_action, %{"open_offer" => %{} = stored} = world),
    do: answered_offer(player_action, stored, world)

  def answered(%PlayerAction{} = player_action, _world), do: player_action

  defp answered_offer(player_action, stored, world) do
    with %{} = pick <- chosen(stored, player_action),
         false <- expired?(stored, world) do
      deal(player_action, stored, pick)
    else
      _ -> player_action
    end
  end

  # An accepted bundle is the buy of each of its items from the giver.
  defp chosen(%{"options" => [_ | _] = options}, %PlayerAction{offer_pick: pick})
       when is_integer(pick),
       do: Enum.at(options, pick)

  defp chosen(%{"items" => [_ | _]} = stored, %PlayerAction{offer_answer: :accept}), do: stored
  defp chosen(%{"item" => %{}} = stored, %PlayerAction{offer_answer: :accept}), do: stored
  defp chosen(_stored, _player_action), do: nil

  # A buy from the giver, or for a counter-offer on a sale (`"receiver"`) the
  # sale to the trader, at the offer's price.
  defp deal(%PlayerAction{} = player_action, %{"items" => [_ | _]} = stored, _pick),
    do: %{player_action | action: Bundle.accepting(stored), offer_answer: :accept}

  defp deal(%PlayerAction{} = player_action, stored, %{"item" => item, "price" => price}) do
    quantity = max(1, item["quantity"] || 1)

    {type, trader} = CounterOffer.accepting(stored)

    action = %SingleAction{
      action_type: type,
      target: trader,
      parameters: %{
        "item_id" => item["id"],
        "quantity" => quantity,
        "price_copper" => div(price, quantity)
      }
    }

    %{player_action | action: action, offer_answer: :accept}
  end

  @doc """
  True when the stored offer can no longer be answered in `world`: the
  player is not at its place, or its giver is not present.
  """
  @spec expired?(map(), map()) :: boolean()
  def expired?(%{"location_id" => place, "giver" => _giver} = stored, world) do
    get_in(world, ["character", "location_id"]) != place or
      CounterOffer.trader(stored) not in List.wrap(world["present_npcs"])
  end

  def expired?(_stored, _world), do: true

  @doc "The stored offer one unanswered turn older, or nil when it has waited 2 turns."
  @spec aged(map()) :: map() | nil
  def aged(%{"age" => age} = stored) when age + 1 < @max_age, do: %{stored | "age" => age + 1}
  def aged(_stored), do: nil

  @doc "The offer as the world state keeps it (`\"open_offer\"`): ids, item, price, options, place, age."
  @spec to_world(t()) :: map()
  def to_world(%__MODULE__{giver: %GameCharacter{slug: giver}} = offer) do
    %{
      "giver" => giver,
      "giver_name" => offer.giver.name,
      "item" => offer.item,
      "price" => offer.price,
      "options" => offer.options,
      "items" => offer.items,
      "location_id" => offer.location_id,
      "age" => offer.age
    }
    |> CounterOffer.put_buyer(offer.receiver)
  end

  @doc "The offer kept in the world state (`to_world/1`), for the GM and Jev."
  @spec from_world(map()) :: t()
  def from_world(%{"giver" => giver} = stored) do
    %__MODULE__{
      giver: %GameCharacter{slug: giver, name: stored["giver_name"] || giver},
      item: stored["item"],
      price: stored["price"],
      options: stored["options"] || [],
      items: stored["items"] || [],
      receiver: CounterOffer.buyer(stored),
      location_id: stored["location_id"],
      age: stored["age"] || 0
    }
  end
end

defmodule TalesForge.Game.Trade.AskingPrice do
  @moduledoc """
  The price a seller asks for an item, from the seller's score toward the
  buyer (issue 853, decision 0012). This is the one price rule. The offer
  and the booked trade both use it (the inventory step), so the GM
  only narrates the price.

  **PROVISIONAL:** the thresholds and the 10% live here and nowhere else.
  """

  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Characters.Memory.Relationships

  @friendly 0.5
  @hostile -0.5

  @doc """
  The `stock` of `seller` with each item at the price that `seller` asks
  the buyer with the slug `buyer` (the character of the sheet). The score is
  read from the seller's fact (`Relationships.score/2`). A seller with
  no id (not read from a row) has the score 0.0; with no seller, the stock
  keeps its prices.
  """
  @spec asked([map()], GameCharacter.t() | nil, String.t() | nil) :: [map()]
  def asked(stock, %GameCharacter{id: seller_id}, buyer) do
    score = Relationships.score(seller_id, Relationships.peer_id(seller_id, buyer))
    Enum.map(stock, &Map.update!(&1, "price_copper", fn price -> of(score, price) end))
  end

  def asked(stock, nil, _buyer), do: stock

  @doc """
  The price in copper that a seller with the score `score` toward the
  buyer asks for an item listed at `listed` copper.

    * score +0.5 or more: 10% off, rounded down to whole copper, and at
      least 1c off when the price is above 1c;
    * score -0.5 or less: 10% on, rounded up to whole copper;
    * else the listed price.

      iex> alias TalesForge.Game.Trade.AskingPrice
      iex> Enum.map([0.5, 0.0, -0.5], &AskingPrice.of(&1, 25))
      [23, 25, 28]
      iex> Enum.map([0.5, 0.0, -0.5], &AskingPrice.of(&1, 5))
      [4, 5, 6]
      iex> Enum.map([0.5, -0.5], &AskingPrice.of(&1, 1))
      [1, 2]
  """
  @spec of(number(), integer()) :: integer()
  def of(score, listed) when score >= @friendly and listed > 1,
    do: listed - max(div(listed, 10), 1)

  def of(score, listed) when score <= @hostile, do: listed + div(listed + 9, 10)
  def of(_score, listed), do: listed
end

defmodule TalesForge.Game.Trade.NamedPrice do
  @moduledoc """
  The price the player names for a buy or a sale, in copper, from their own
  words: "for 12 copper", "for twelve copper", "at 12c", "for a silver"
  (Fredrik's rule, 2026-10-22; Gentry's session 89bfac5d T9, "I offer to
  sell Hilde my hunting knife for 12 copper", paid 15c). A count with no
  coin word is not a price.

      iex> TalesForge.Game.Trade.NamedPrice.of("I sell Hilde my hunting knife for 12 copper.")
      12
      iex> TalesForge.Game.Trade.NamedPrice.of("I offer twelve copper for it, no, for twelve copper")
      12
      iex> TalesForge.Game.Trade.NamedPrice.of("I buy the spearhead at 25c")
      25
      iex> TalesForge.Game.Trade.NamedPrice.of("I sell it for a silver")
      10
      iex> TalesForge.Game.Trade.NamedPrice.of("I sell my two knives to Hilde")
      nil
  """

  alias TalesForge.Game.Trade.Offer
  alias TalesForge.Game.Trade.Trade

  @words %{
    "a" => 1,
    "an" => 1,
    "one" => 1,
    "two" => 2,
    "three" => 3,
    "four" => 4,
    "five" => 5,
    "six" => 6,
    "seven" => 7,
    "eight" => 8,
    "nine" => 9,
    "ten" => 10,
    "eleven" => 11,
    "twelve" => 12,
    "fifteen" => 15,
    "twenty" => 20,
    "thirty" => 30,
    "forty" => 40,
    "fifty" => 50,
    "hundred" => 100
  }

  @coins %{
    "c" => 1,
    "copper" => 1,
    "coppers" => 1,
    "silver" => 10,
    "silvers" => 10,
    "gold" => 500
  }

  @number @words |> Map.keys() |> Enum.sort_by(&(-byte_size(&1))) |> Enum.join("|")
  @price ~r/\b(?:for|at)\s+(\d+|#{@number})\s*(coppers|copper|silvers|silver|gold|c)\b/i

  @doc "The named price in copper, or nil."
  @spec of(String.t() | nil) :: pos_integer() | nil
  def of(text) when is_binary(text) do
    case Regex.scan(@price, text) |> List.last() do
      [_, n, coin] -> amount(String.downcase(n)) * @coins[String.downcase(coin)]
      nil -> nil
    end
  end

  def of(_text), do: nil

  @doc """
  The price a buy or a sale is made at when the player names `named`, the
  trader's own price being `hers`: at once at the named price when it is at
  least as good for her (a sale to her at or below her price, a purchase
  from her at or above it), else `:counter`: her price stays an open offer
  the player can accept (`TalesForge.Game.Trade.Offer`). No named price is her price.

      iex> TalesForge.Game.Trade.NamedPrice.settle(:sell, 12, 15)
      {:at, 12}
      iex> TalesForge.Game.Trade.NamedPrice.settle(:sell, 20, 15)
      :counter
      iex> TalesForge.Game.Trade.NamedPrice.settle(:buy, 25, 20)
      {:at, 25}
      iex> TalesForge.Game.Trade.NamedPrice.settle(:buy, 15, 20)
      :counter
      iex> TalesForge.Game.Trade.NamedPrice.settle(:buy, nil, 20)
      {:at, 20}
  """
  @spec settle(:buy | :sell, pos_integer() | nil, integer()) :: {:at, integer()} | :counter
  def settle(_kind, nil, hers), do: {:at, hers}
  def settle(:sell, named, hers) when named <= hers, do: {:at, named}
  def settle(:buy, named, hers) when named >= hers, do: {:at, named}
  def settle(_kind, _named, _hers), do: :counter

  @doc ~s(`%{"named_price" => n}` for the words, or none: intent parameters.)
  @spec params(String.t() | nil) :: map()
  def params(text) do
    case of(text) do
      nil -> %{}
      price -> %{"named_price" => price}
    end
  end

  @doc """
  The trade at her price `trade` settled against the `named` price (`TalesForge.Game.Trade.NamedPrice.settle/3`):
  `{:trade, trade}` at the price it is made at, or `{:ok, offer}`, her price
  open for the player to accept. A counter-offer on a sale has the trader as
  its `receiver` (she buys from the player).
  """
  @spec deal(:buy | :sell, Trade.t(), pos_integer() | nil) ::
          {:trade, Trade.t()} | {:ok, Offer.t()}
  def deal(kind, %Trade{} = trade, named) do
    case settle(kind, named, trade.price) do
      {:at, price} ->
        {:trade, %{trade | price: price}}

      :counter ->
        receiver = if kind == :sell, do: trade.receiver

        {:ok,
         %Offer{giver: trade.giver, receiver: receiver, item: trade.item, price: trade.price}}
    end
  end

  defp amount(n), do: @words[n] || String.to_integer(n)
end
