defmodule TalesForge.Game.Ledger.Start do
  @moduledoc """
  Issue #922 (decision 0025): the starting facts of a session's fact ledger,
  built from its characters, and the engine-charged spend.

  The starting facts hold, for each character: the person and its place,
  its purse in copper, and its goods with their quantities. A player
  character's goods are its inventory (the shared basics and the class kit,
  `TalesForge.Characters.Creation.Kit`). An NPC's goods are its stock, with
  a `price` fact for each stock price and a `buys` fact when its definition
  lists what it buys (`Characters.Roster`, `Characters.Seeding`). Ledger ids
  are the character ids (decision 0027).

  A `started` fact marks a ledger that `TalesForge.Game.Instance` built this
  way. Only such a ledger gets the facts of a character that joins later.
  """

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Repo
  alias TalesForge.World.Prices

  @typedoc "A character row as the starting facts read it."
  @type character :: %{
          id: String.t(),
          name: String.t() | nil,
          controller: String.t(),
          location_id: String.t() | nil,
          inventory: [map()],
          coins: map(),
          definition: map() | nil
        }

  @doc """
  The starting facts of `session_id` for the characters that `rows` does
  not know yet: all of them, with a `started` fact, when the ledger is
  empty; the new ones when the ledger has a `started` fact; none otherwise
  (a ledger that tests seeded).
  """
  @spec facts(Ecto.UUID.t(), [Facts.row()]) :: [map()]
  def facts(session_id, rows) do
    started? = Facts.facts(rows, "started") != []

    cond do
      rows == [] -> [%{"fact" => "started"} | character_facts(session_id, [])]
      started? -> character_facts(session_id, Facts.people(rows))
      true -> []
    end
  end

  defp character_facts(session_id, known) do
    session_id
    |> characters()
    |> Enum.reject(&(&1.id in known))
    |> Enum.flat_map(&facts_of/1)
  end

  defp characters(session_id) do
    Repo.all(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id,
        order_by: [asc: c.slug],
        select: %{
          id: c.id,
          name: c.name,
          controller: c.controller,
          location_id: c.location_id,
          inventory: c.inventory,
          coins: c.coins,
          definition: c.definition
        }
    )
  end

  @doc "The starting facts of one character."
  @spec facts_of(character()) :: [map()]
  def facts_of(character) do
    id = character.id
    values = values()

    goods =
      Enum.map(character.inventory || [], &goods(&1, values)) |> Enum.filter(&(&1.quantity > 0))

    [
      %{"fact" => "thing", "id" => id, "name" => character.name || id, "kind" => "person"},
      %{"fact" => "at", "thing" => id, "place" => character.location_id},
      %{
        "fact" => "purse",
        "who" => id,
        "copper" => Prices.coin_total_copper(character.coins || %{})
      }
    ] ++
      Enum.flat_map(goods, &item_facts(id, &1)) ++
      trade_facts(character, goods)
  end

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

  defp item_facts(who, goods) do
    thing =
      %{"fact" => "thing", "id" => goods.id, "name" => goods.name, "kind" => "item"}
      |> then(&if goods.value, do: Map.put(&1, "copper_value", goods.value), else: &1)

    [
      thing,
      %{"fact" => "at", "thing" => goods.id, "place" => who, "quantity" => goods.quantity}
    ] ++
      if goods.price,
        do: [
          %{"fact" => "price", "seller" => who, "item" => goods.id, "copper" => goods.price}
        ],
        else: []
  end

  # An NPC's trade rules from its definition: what it buys and what it serves.
  defp trade_facts(%{controller: "gm"} = character, goods) do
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

    buys ++ served
  end

  defp trade_facts(_player, _goods), do: []
end

defmodule TalesForge.Game.Ledger.Commands do
  @moduledoc """
  Issue #922 (decision 0025): the slash commands of the fact ledger
  (`TalesForge.Game.Ledger`) and the engine-charged spend. Each command is
  parsed from its text, then checked against the facts. A check returns the
  facts to book and the reply, or the refusal reason. Pure: nothing here
  writes.
  """

  alias TalesForge.Game.Ledger.{Allowed, Facts}
  alias TalesForge.World.Prices

  @doc "The command of a slash input, or :error."
  @spec parse(String.t()) :: {:ok, term()} | :error
  def parse(input) do
    case input |> String.downcase() |> String.split() do
      ["/pick", "up" | [_ | _] = rest] -> {:ok, {:pick_up, count(rest)}}
      [verb | rest] -> verb(verb, rest)
    end
  end

  defp verb("/look", []), do: {:ok, :look}
  defp verb("/accept", []), do: {:ok, :accept}
  defp verb("/decline", []), do: {:ok, :decline}
  defp verb("/drop", [_ | _] = rest), do: {:ok, {:drop, count(rest)}}
  defp verb("/buy", rest), do: two(:buy, rest, "from")
  defp verb("/sell", rest), do: two(:sell, rest, "to")
  defp verb("/give", rest), do: give(rest)
  defp verb("/offer", [_ | _] = rest), do: {:ok, {:offer, count(rest)}}
  defp verb(_verb, _rest), do: :error

  # `{quantity or :all, item words}`: a leading number is the quantity.
  defp count([n | [_ | _] = rest] = words) do
    case Integer.parse(n) do
      {q, ""} when q > 0 -> {q, Enum.join(rest, " ")}
      _not_a_number -> {:all, Enum.join(words, " ")}
    end
  end

  defp count(words), do: {:all, Enum.join(words, " ")}

  # A verb with an item and a person, split at `prep`.
  defp two(verb, rest, prep) do
    case Enum.split_while(rest, &(&1 != prep)) do
      {[_ | _] = item, [^prep, _ | _] = to} ->
        {:ok, {verb, count(item), to |> tl() |> Enum.join(" ")}}

      _ ->
        :error
    end
  end

  # `/give <item> to <person>` or `/give <amount> to <person>`: an amount is
  # a number and coin words only.
  defp give(rest) do
    case two(:give, rest, "to") do
      {:ok, {:give, {:all, _words} = item, person}} ->
        {:ok, {:give, item, person}}

      {:ok, {:give, {n, units}, person}} ->
        {:ok, give_coins(n, units, person) || {:give, {n, units}, person}}

      :error ->
        :error
    end
  end

  @units %{"copper" => 1, "silver" => 10, "gold" => 500}

  defp give_coins(n, units, person) do
    words = String.split(units)

    if Enum.all?(words, &Map.has_key?(@units, String.trim_trailing(&1, "s"))) do
      unit = words |> hd() |> String.trim_trailing("s")
      {:give_coins, n * @units[unit], person}
    end
  end

  @doc "\"you see: - axe - small pouch\": the items on the ground here."
  @spec look([Facts.row()], String.t()) :: String.t()
  def look(rows, actor) do
    items = Enum.map(Facts.ground(rows, Facts.place(rows, actor)), &shown/1)
    Enum.join(["you see:" | Enum.map(items, &"- #{&1}")], " ")
  end

  defp shown(%{name: name, quantity: 1}), do: name
  defp shown(%{name: name, quantity: q}), do: "#{q} #{name}"

  @doc "Checks a command against the facts: `{:ok, facts, reply}` or `{:refused, reason}`."
  @spec check([Facts.row()], String.t(), term()) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def check(rows, actor, {:pick_up, args}), do: pick_up(rows, actor, args)
  def check(rows, actor, {:drop, args}), do: drop(rows, actor, args)
  def check(rows, actor, {:offer, args}), do: offer(rows, actor, args)
  def check(rows, actor, {:buy, args, person}), do: buy(rows, actor, {args, person})
  def check(rows, actor, {:sell, args, person}), do: sell(rows, actor, {args, person})
  def check(rows, actor, {:give, args, person}), do: give(rows, actor, {args, person})

  def check(rows, actor, {:give_coins, copper, person}),
    do: give_coin(rows, actor, {copper, person})

  def check(rows, actor, answer) when answer in [:accept, :decline] do
    case Allowed.open_offer(rows, actor) do
      nil -> {:refused, "no offer is open"}
      offer -> answer(rows, actor, {offer, answer})
    end
  end

  def check(_rows, _actor, _command), do: {:refused, "unknown command"}

  defp pick_up(rows, actor, {want, word}) do
    here = {:ground, Facts.place(rows, actor)}

    case Facts.resolve(rows, Facts.perceived(rows, actor).ground, word) do
      nil ->
        {:refused, "you see no #{word} here"}

      item ->
        with {:ok, n} <- amount(rows, {item, here, want}) do
          {:ok, move(rows, {item, n}, {here, actor}),
           "You pick up #{what(rows, {item, n}, want)}."}
        end
    end
  end

  defp drop(rows, actor, {want, word}) do
    with {:ok, item, n} <- carried(rows, actor, {word, want}) do
      ground = {:ground, Facts.place(rows, actor)}
      {:ok, move(rows, {item, n}, {actor, ground}), "You drop #{what(rows, {item, n}, want)}."}
    end
  end

  defp buy(rows, actor, {{want, word}, npc_word}) do
    with {:ok, npc} <- person(rows, actor, npc_word),
         {:ok, item} <- stocked(rows, npc, word),
         {:ok, n} <- stock(rows, npc, {item, want}) do
      bought(rows, actor, {npc, item, n})
    end
  end

  defp bought(rows, actor, {npc, item, n}) do
    price = Facts.price(rows, npc, item)

    with :ok <- priced(rows, {npc, item}, price),
         :ok <- coin(rows, {actor, price * n}, "you have too little coin") do
      to = if Facts.served?(rows, npc, item), do: "gone", else: actor
      facts = move(rows, {item, n}, {npc, to}) ++ pay(rows, {actor, npc}, price * n)

      {:ok, facts,
       "You buy #{some(rows, item, n)} from #{Facts.name(rows, npc)} for #{price * n} copper."}
    end
  end

  defp sell(rows, actor, {{want, word}, npc_word}) do
    with {:ok, npc} <- person(rows, actor, npc_word),
         {:ok, item, n} <- carried(rows, actor, {word, want}),
         :ok <- buys(rows, npc, item) do
      sold(rows, actor, {npc, item, n})
    end
  end

  defp sold(rows, actor, {npc, item, n}) do
    price = Facts.sale_price(rows, npc, item)

    with :ok <- priced(rows, {npc, item}, price),
         :ok <- coin(rows, {npc, price * n}, "#{Facts.name(rows, npc)} has too little coin") do
      facts = move(rows, {item, n}, {actor, npc}) ++ pay(rows, {npc, actor}, price * n)

      {:ok, facts,
       "You sell #{some(rows, item, n)} to #{Facts.name(rows, npc)} for #{price * n} copper."}
    end
  end

  defp give(rows, actor, {{want, word}, person_word}) do
    with {:ok, person} <- person(rows, actor, person_word),
         {:ok, item, n} <- carried(rows, actor, {word, want}) do
      facts = move(rows, {item, n}, {actor, person})
      {:ok, facts, "You give #{some(rows, item, n)} to #{Facts.name(rows, person)}."}
    end
  end

  defp give_coin(rows, actor, {copper, person_word}) do
    with {:ok, person} <- person(rows, actor, person_word),
         :ok <- coin(rows, {actor, copper}, "you have too little coin") do
      {:ok, pay(rows, {actor, person}, copper),
       "You give #{Prices.money(copper)} to #{Facts.name(rows, person)}."}
    end
  end

  defp offer(rows, seller, {want, word}) do
    with {:ok, item} <- stocked(rows, seller, word),
         {:ok, n} <- stock(rows, seller, {item, want}),
         price = Facts.price(rows, seller, item),
         :ok <- priced(rows, {seller, item}, price) do
      copper = price * n
      offer = offer_fact(rows, seller, {item, n, copper})

      {:ok, [offer],
       "#{Facts.name(rows, seller)} offers #{some(rows, item, n)} for #{copper} copper."}
    end
  end

  # Accepting runs the trade of the offer through the checks of a buy.
  defp answer(rows, buyer, {offer, :accept}) do
    %{seller: seller, item: item, quantity: n, copper: copper} = offer

    with {:ok, ^n} <- stock(rows, seller, {item, n}),
         :ok <- coin(rows, {buyer, copper}, "you have too little coin") do
      to = if Facts.served?(rows, seller, item), do: "gone", else: buyer
      facts = move(rows, {item, n}, {seller, to}) ++ pay(rows, {buyer, seller}, copper)

      {:ok, [close(offer) | facts],
       "You buy #{some(rows, item, n)} from #{Facts.name(rows, seller)} for #{copper} copper."}
    else
      {:ok, _less} -> {:refused, "#{Facts.name(rows, seller)} has no #{Facts.name(rows, item)}"}
      refused -> refused
    end
  end

  defp answer(rows, _actor, {offer, :decline}),
    do:
      {:ok, [close(offer)],
       "You decline the #{Facts.name(rows, offer.item)} from #{Facts.name(rows, offer.seller)}."}

  defp close(offer), do: %{"fact" => "offer", "to" => offer.to, "open" => false}

  # The offer goes to the one other person here, or to nobody when more are here.
  defp offer_fact(rows, seller, {item, n, copper}) do
    to =
      case Facts.perceived(rows, seller).people do
        [one] -> one
        _none_or_many -> nil
      end

    %{
      "fact" => "offer",
      "seller" => seller,
      "to" => to,
      "item" => item,
      "quantity" => n,
      "copper" => copper
    }
  end

  @doc "The engine charges `copper` to `actor`, paid to `payee` when there is one."
  @spec spend([Facts.row()], {String.t(), integer(), String.t() | nil, String.t() | nil}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def spend(rows, {actor, copper, payee, why}) do
    with true <- is_integer(copper) and copper > 0,
         :ok <- coin(rows, {actor, copper}, "you have too little coin") do
      paid =
        if payee,
          do: pay(rows, {actor, payee}, copper),
          else: [purse_fact(actor, change(Facts.purse(rows, actor), -copper))]

      fact = %{"fact" => "spend", "who" => actor, "to" => payee, "copper" => copper, "why" => why}

      {:ok, [fact | paid],
       "You pay #{Prices.money(copper)}#{if why, do: " for #{why}", else: ""}."}
    else
      false -> {:refused, "the cost is not a positive amount"}
      refused -> refused
    end
  end

  # The person `word` names among the people the actor perceives, or a refusal.
  defp person(rows, actor, word) do
    case Facts.resolve(rows, Facts.perceived(rows, actor).people, word) do
      nil -> {:refused, "you see no #{word} here"}
      person -> {:ok, person}
    end
  end

  # The item `word` names among what `actor` carries, and how many move.
  defp carried(rows, actor, {word, want}) do
    ids = Enum.map(Facts.inventory(rows, actor), & &1.id)

    case Facts.resolve(rows, ids, word) do
      nil -> {:refused, "you carry no #{word}"}
      item -> with {:ok, n} <- amount(rows, {item, actor, want}), do: {:ok, item, n}
    end
  end

  # The item word resolves against the stock of the seller and what the
  # seller sells, so a sold-out item is refused for no stock.
  defp stocked(rows, seller, word) do
    ids = Enum.map(Facts.inventory(rows, seller), & &1.id)

    case Facts.resolve(rows, ids, word) || Facts.resolve(rows, Facts.sold(rows, seller), word) do
      nil -> {:refused, "#{Facts.name(rows, seller)} has no #{word}"}
      item -> {:ok, item}
    end
  end

  # How many of `item` the seller has, when the buyer wants `want`.
  defp stock(rows, seller, {item, want}) do
    case amount(rows, {item, seller, want}) do
      {:ok, n} ->
        {:ok, n}

      {:refused, _reason} ->
        {:refused, "#{Facts.name(rows, seller)} has no #{Facts.name(rows, item)}"}
    end
  end

  # How many move from the stack of `item` at `place`: all of it, or `want`.
  defp amount(rows, {item, place, want}) do
    have = Facts.quantity(rows, item, place)

    cond do
      have == 0 -> {:refused, "there is no #{Facts.name(rows, item)}"}
      want == :all -> {:ok, have}
      want > have -> {:refused, "there are only #{have} #{Facts.name(rows, item)}"}
      true -> {:ok, want}
    end
  end

  defp priced(rows, {npc, item}, price) when is_nil(price) or price <= 0,
    do: {:refused, "#{Facts.name(rows, npc)} does not sell #{Facts.name(rows, item)}"}

  defp priced(_rows, _who, _price), do: :ok

  defp buys(rows, npc, item) do
    if Facts.buys?(rows, npc, item),
      do: :ok,
      else: {:refused, "#{Facts.name(rows, npc)} does not buy #{Facts.name(rows, item)}"}
  end

  defp coin(rows, {who, copper}, reason) do
    if Facts.purse(rows, who) < copper, do: {:refused, reason}, else: :ok
  end

  # `n` of `item` move from `from` to `to`.
  defp move(rows, {item, n}, {from, to}) do
    [
      at(item, from, Facts.quantity(rows, item, from) - n),
      at(item, to, Facts.quantity(rows, item, to) + n)
    ]
  end

  defp at(item, {:ground, place}, n),
    do: %{"fact" => "at", "thing" => item, "place" => "ground", "in" => place, "quantity" => n}

  defp at(item, place, n),
    do: %{"fact" => "at", "thing" => item, "place" => place, "quantity" => n}

  # `copper` moves from `from` to `to`.
  defp pay(rows, {from, to}, copper) do
    [
      purse_fact(from, change(Facts.purse(rows, from), -copper)),
      purse_fact(to, change(Facts.purse(rows, to), copper))
    ]
  end

  # The copper of a purse after `delta` copper, through the coin helpers:
  # change across coin types, for example 3 copper from 1 silver, leaves 7.
  defp change(copper, delta) when delta < 0,
    do: Prices.coin_total_copper(Prices.deduct_coins(%{"copper" => copper}, -delta))

  defp change(copper, delta),
    do: Prices.coin_total_copper(Prices.add_coins(%{"copper" => copper}, delta))

  defp purse_fact(who, copper), do: %{"fact" => "purse", "who" => who, "copper" => copper}

  # "the axe", "2 axe", or "the axe" for the whole stack.
  defp what(rows, {item, _n}, :all), do: "the #{Facts.name(rows, item)}"
  defp what(rows, {item, n}, _want), do: some(rows, item, n)

  defp some(rows, item, 1), do: "the #{Facts.name(rows, item)}"
  defp some(rows, item, n), do: "#{n} #{Facts.name(rows, item)}"
end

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
    people = for {id, %{"kind" => "person"}} <- Facts.things(rows), id != actor, do: id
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
        do: "#{name} from #{npc}"
  end

  # The targets of /sell: "axe to brenna" for each carried item a perceived
  # person buys and can pay for.
  defp sell_targets(rows, actor, people) do
    for %{id: item, name: name} <- Facts.inventory(rows, actor),
        npc <- people,
        Facts.buys?(rows, npc, item),
        price = Facts.sale_price(rows, npc, item),
        is_integer(price) and price > 0 and Facts.purse(rows, npc) >= price,
        do: "#{name} to #{npc}"
  end

  @yes ~w(yes yes. yea yeah aye ok okay sure)
  @no ~w(no no. nope nah)

  @doc """
  The two-step rule: the answer that the words `text` of `actor` give to an
  open offer (`{:ok, "/accept"}` or `{:ok, "/decline"}`), `:none` when the
  words are a yes or a no and no offer to `actor` is open (just talk), or
  nil when Jev reads the words.
  """
  @spec answer([Facts.row()], String.t(), String.t()) :: {:ok, String.t()} | :none | nil
  def answer(rows, actor, text) do
    word = text |> String.trim() |> String.downcase()
    said = if word in @yes, do: "/accept", else: if(word in @no, do: "/decline")

    cond do
      said == nil -> nil
      open_offer(rows, actor) == nil -> :none
      true -> {:ok, said}
    end
  end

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
