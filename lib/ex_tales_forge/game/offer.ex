defmodule TalesForge.Game.Offer do
  @moduledoc """
  A price a trader names for an item, before anyone accepts: the `giver`
  would hand over `item` for `price` copper (for the whole quantity). An
  offer moves nothing (`docs/design-trade-offers.md`). Asking a price ("How
  much for a mug of ale?") is an offer, never a purchase (dev lead's call
  on #470's retest, 2026-10-18); a purchase is the offer the `receiver`
  accepts, made the one `TalesForge.Game.Trade` to execute.

  `to_trade/2` makes the accepted offer that trade.

  An unclear buy ("I order a meal") is an offer with no `item` and the
  seller's matching stock as `options` (2-3, cheapest first). The player
  picks one, and the pick is the purchase. A plain yes that picks none is
  unclear: nothing moves and the seller asks which one
  (`TalesForge.Game.Clarify`).

  An offer of several items ("the stew and the cheese", `items`) has the sum
  as its `price`; accepting it buys each item at its stock price, or none.
  "Stew or cheese" is no bundle: it is the pick-one `options`.

  A session has at most one open offer, kept in its world state
  (`"open_offer"`, `to_world/1`). The player answers it on the next turn
  (`answered/2` makes an accept the purchase); it expires when answered,
  when the player leaves the place or the giver is gone (`expired?/2`),
  after 2 turns with no answer (`aged/1`), or when a new offer replaces it.

      iex> alias TalesForge.Game.Offer
      iex> brenna = %TalesForge.GameCharacter{name: "Brenna Holt"}
      iex> offer = %Offer{giver: brenna, item: %{"id" => "ale_mug", "name" => "Ale", "quantity" => 1}, price: 2}
      iex> Offer.text(offer)
      "Brenna Holt sells Ale for 2c"
      iex> Offer.text(%Offer{giver: brenna, item: nil, price: nil, options: [
      ...>   %{"item" => %{"id" => "stew", "name" => "Stew"}, "price" => 5},
      ...>   %{"item" => %{"id" => "bread", "name" => "Bread and Cheese"}, "price" => 3}]})
      "Brenna Holt has Stew for 5c, or Bread and Cheese for 3c"
      iex> Offer.asked?("How much for a mug of ale, Brenna?")
      true
      iex> Offer.asked?("I buy a mug of ale. Is it cold?")
      false
  """

  alias TalesForge.Game.Bundle
  alias TalesForge.Game.CounterOffer
  alias TalesForge.Game.Schemas.{PlayerAction, SingleAction}
  alias TalesForge.Game.Trade
  alias TalesForge.GameCharacter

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

      iex> alias TalesForge.Game.Schemas.SingleAction
      iex> TalesForge.Game.Offer.asked(%SingleAction{action_type: :ask_price, target: "ale_mug"})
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

  @doc "True when the words only ask (every sentence a question): a price, not a purchase."
  @spec asked?(String.t() | nil) :: boolean()
  def asked?(text) when is_binary(text) do
    sentences = Regex.split(~r/(?<=[.!?;])\s+/, String.trim(text), trim: true)
    sentences != [] and Enum.all?(sentences, &String.ends_with?(&1, "?"))
  end

  def asked?(_text), do: false

  @doc """
  The kinds of goods in `stock` with more than one item, each with its items
  (at most 3, cheapest first): what a player can ask for without naming an
  item ("a meal"). Jev gets them as targets; the words are its to read.

      iex> stock = [%{"id" => "stew", "name" => "Bowl of Stew", "price_copper" => 5},
      ...>   %{"id" => "ale_mug", "name" => "Ale", "price_copper" => 2},
      ...>   %{"id" => "bread", "name" => "Bread and Cheese", "price_copper" => 2}]
      iex> TalesForge.Game.Offer.kinds(stock) |> Enum.map(fn {kind, items} -> {kind, Enum.map(items, & &1["id"])} end)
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
  (`TalesForge.Game.Trade`). An accept that picks none of an unclear buy's
  options buys nothing (the turn clarifies first, `TalesForge.Game.Clarify`).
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
    quantity = item["quantity"] || 1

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
