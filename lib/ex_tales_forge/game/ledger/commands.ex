defmodule TalesForge.Game.Ledger.Commands do
  @moduledoc """
  Issue #922 (decision 0025): the slash commands of the fact ledger
  (`TalesForge.Game.Ledger`) and the engine-charged spend. Each command is
  parsed from its text, then checked against the facts. A check returns the
  facts to book and the reply, or the refusal reason. Pure: nothing here
  writes.
  """

  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Ledger.Hooks
  alias TalesForge.Game.Ledger.Offers
  alias TalesForge.World.Coins
  alias TalesForge.World.Prices

  @doc """
  The reply and the new ledger rows for `result`, the check of the input
  `input` of `actor` on `rows`: the facts at the next tick, or one
  `ledger.refusal` row at this tick.
  """
  @spec booked([Facts.row()], {String.t() | nil, String.t()}, term()) :: {term(), [Facts.row()]}
  def booked(rows, {actor, _input}, {:ok, facts, reply}) do
    tick = Facts.tick(rows) + 1

    {{:ok, reply},
     Enum.map(facts, &%{kind: "ledger.fact", tick: tick, actor: actor, payload: &1})}
  end

  def booked(rows, {actor, input}, {:refused, reason}) do
    refusal = %{
      kind: "ledger.refusal",
      tick: Facts.tick(rows),
      actor: actor,
      payload: %{"actor" => actor, "input" => input, "reason" => reason}
    }

    {{:refused, "The engine refuses: #{reason}."}, [refusal]}
  end

  @doc "The command of a slash input, or :error."
  @spec parse(String.t()) :: {:ok, term()} | :error
  def parse(input) do
    case input |> String.downcase() |> String.split() do
      ["/pick", "up" | [_ | _] = rest] -> {:ok, {:pick_up, count(rest)}}
      [verb | rest] -> verb(verb, rest)
    end
  end

  defp verb("/look", []), do: {:ok, :look}
  defp verb("/leads", []), do: {:ok, :leads}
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
  # `/leads` only reads: no facts, so it books nothing and uses no tick.
  def check(rows, actor, :leads), do: {:ok, [], Hooks.Request.leads(rows, actor)}
  def check(rows, actor, {:pick_up, args}), do: pick_up(rows, actor, args)
  def check(rows, actor, {:drop, args}), do: drop(rows, actor, args)
  def check(rows, actor, {:offer, args}), do: offer(rows, actor, args)
  def check(rows, actor, {:buy, args, person}), do: buy(rows, actor, {args, person})
  def check(rows, actor, {:sell, args, person}), do: sell(rows, actor, {args, person})
  def check(rows, actor, {:give, args, person}), do: give(rows, actor, {args, person})

  def check(rows, actor, {:give_coins, copper, person}),
    do: give_coin(rows, actor, {copper, person})

  def check(rows, actor, answer) when answer in [:accept, :decline] do
    case Offers.open(rows, actor) do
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

  # A buy or an offer with no number is for one (decision 0028): a seller's
  # stock is not the buyer's stack.
  defp buy(rows, actor, {{want, word}, npc_word}) do
    with {:ok, npc} <- person(rows, actor, npc_word),
         {:ok, item} <- stocked(rows, npc, word),
         {:ok, n} <- stock(rows, npc, {item, one(want)}) do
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
         {:ok, n} <- stock(rows, seller, {item, one(want)}),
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

  @doc "The engine pays `copper` to `actor` from outside the ledger's purses, for example a wage."
  @spec earn([Facts.row()], {String.t(), integer(), String.t() | nil}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def earn(rows, {actor, copper, why}) when is_integer(copper) and copper > 0 do
    fact = %{"fact" => "earn", "who" => actor, "copper" => copper, "why" => why}

    {:ok, [fact, purse_fact(actor, change(Facts.purse(rows, actor), copper))],
     "You earn #{Prices.money(copper)}#{if why, do: " for #{why}", else: ""}."}
  end

  def earn(_rows, _earning), do: {:refused, "the pay is not a positive amount"}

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

  defp one(:all), do: 1
  defp one(n), do: n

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
    do: Coins.coin_total_copper(Coins.deduct_coins(%{"copper" => copper}, -delta))

  defp change(copper, delta),
    do: Coins.coin_total_copper(Coins.add_coins(%{"copper" => copper}, delta))

  defp purse_fact(who, copper), do: %{"fact" => "purse", "who" => who, "copper" => copper}

  # "the axe", "2 axe", or "the axe" for the whole stack.
  defp what(rows, {item, _n}, :all), do: "the #{Facts.name(rows, item)}"
  defp what(rows, {item, n}, _want), do: some(rows, item, n)

  defp some(rows, item, 1), do: "the #{Facts.name(rows, item)}"
  defp some(rows, item, n), do: "#{n} #{Facts.name(rows, item)}"
end
