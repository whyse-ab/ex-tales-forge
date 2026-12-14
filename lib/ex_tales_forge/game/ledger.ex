defmodule TalesForge.Game.Ledger do
  @moduledoc """
  Spike #914 (decision 0025, facts first, prose after): stew trade as a typed
  MUD on an append-only fact ledger. The ledger itself calls no LLM and no
  Jev: `TalesForge.Game.Ledger.Talk` (#915) puts words on top of it.

  The ledger is the session's `session_events` rows of kind `ledger.fact` and
  `ledger.refusal`, in `seq` order. `TalesForge.Game.Instance` holds them in
  memory and loads them from Postgres when it starts.

  A fact payload is one of:

    * `%{"fact" => "thing", "id" => id, "name" => name, "kind" => "item" | "person"}`
    * `%{"fact" => "at", "thing" => id, "place" => place}`: where an item or a person is.
      The place of a person is a place id. The place of an item is a person id
      (the person carries it), `"ground"` (it lies on the ground of the place in
      `"in"`) or `"gone"` (eaten or used up).
    * `%{"fact" => "purse", "who" => id, "copper" => copper}`: the purse after a change.
    * `%{"fact" => "price", "seller" => id, "item" => id, "copper" => copper}`
    * `%{"fact" => "served", "seller" => id, "item" => id}`: the buyer eats or drinks it on the spot.
    * `%{"fact" => "offer", "seller" => id, "item" => id, "copper" => copper}`: a seller
      offers an item in stock at its price (#915). Nothing moves.

  A refusal payload is `%{"actor" => id, "input" => text, "reason" => reason}`.

  Inventory, purse and the game time tick come from the facts. An accepted
  command appends its facts and uses one tick. A refusal appends a refusal
  fact, moves nothing and uses no tick. `/look` reads the facts and appends
  nothing.

  The spike stays off until the live game loop uses it (#916): nothing
  outside tests calls it.
  """

  import Ecto.Query

  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo

  @fact "ledger.fact"
  @refusal "ledger.refusal"

  @typedoc "A ledger row (`t:TalesForge.Game.Ledger.Facts.row/0`)."
  @type row :: Facts.row()

  @doc "The session's ledger rows, oldest first."
  @spec load(Ecto.UUID.t()) :: [row()]
  def load(session_id) do
    Repo.all(
      from e in SessionEvent,
        where: e.game_session_id == ^session_id and e.kind in [@fact, @refusal],
        order_by: fragment("seq"),
        select: %{kind: e.kind, tick: e.tick, actor: e.actor, payload: e.payload}
    )
  end

  @doc "Appends the starting facts of the spike world, at tick 0, and returns the ledger with them."
  @spec seed(Ecto.UUID.t(), [row()], [map()]) :: [row()]
  def seed(session_id, rows, facts),
    do:
      append(session_id, rows, Enum.map(facts, &%{kind: @fact, tick: 0, actor: nil, payload: &1}))

  @doc """
  Answers one ledger `request` of `Game.Instance` on the ledger `rows`, and
  returns `{reply, rows}`:

    * `{:command, actor, input}`: runs one slash command of `actor`. Input that
      starts with no `/` is speech or free text for Jev
      (`TalesForge.Game.Ledger.Talk`) and changes nothing.
    * `{:resolve, actor, input}`: as `:command`, but replies `{reply, rows}`
      with the new ledger rows of the command, for the narration.
    * `{:seed, facts}`: appends starting facts at tick 0 and replies the ledger.
    * `:ledger`: replies the ledger.
    * `{:allowed, actor}`: replies the commands `actor` can use now.
  """
  @spec ask(Ecto.UUID.t(), [row()], term()) :: {term(), [row()]}
  def ask(session_id, rows, {:command, actor, "/" <> _ = input}) do
    case parse(input) do
      {:ok, :look} -> {{:ok, look(rows, actor)}, rows}
      {:ok, command} -> outcome({session_id, rows}, {actor, input}, check(rows, actor, command))
      :error -> outcome({session_id, rows}, {actor, input}, {:refused, "unknown command"})
    end
  end

  def ask(_session_id, rows, {:command, _actor, _input}),
    do: {{:error, "Only a slash command goes to the engine."}, rows}

  def ask(session_id, rows, {:resolve, actor, input}) do
    {reply, all} = ask(session_id, rows, {:command, actor, input})
    {{reply, Enum.drop(all, length(rows))}, all}
  end

  def ask(session_id, rows, {:seed, facts}) do
    rows = seed(session_id, rows, facts)
    {rows, rows}
  end

  def ask(_session_id, rows, :ledger), do: {rows, rows}
  def ask(_session_id, rows, {:allowed, actor}), do: {Facts.allowed(rows, actor), rows}

  @doc "The game time tick (`TalesForge.Game.Ledger.Facts.tick/1`)."
  @spec tick([row()]) :: integer()
  defdelegate tick(rows), to: Facts

  @doc "The ids of the items `who` carries (`TalesForge.Game.Ledger.Facts.inventory/2`)."
  @spec inventory([row()], String.t()) :: [String.t()]
  defdelegate inventory(rows, who), to: Facts

  @doc "The copper in the purse of `who` (`TalesForge.Game.Ledger.Facts.purse/2`)."
  @spec purse([row()], String.t()) :: integer()
  defdelegate purse(rows, who), to: Facts

  # The command of a slash input, or :error.
  defp parse(input) do
    case input |> String.downcase() |> String.split() do
      ["/look"] -> {:ok, :look}
      ["/pick", "up" | [_ | _] = item] -> {:ok, {:pick_up, Enum.join(item, " ")}}
      ["/buy" | rest] -> buy(rest)
      ["/offer" | [_ | _] = item] -> {:ok, {:offer, Enum.join(item, " ")}}
      _ -> :error
    end
  end

  defp buy(rest) do
    case Enum.split_while(rest, &(&1 != "from")) do
      {[_ | _] = item, ["from", _ | _] = from} ->
        {:ok, {:buy, Enum.join(item, " "), from |> tl() |> Enum.join(" ")}}

      _ ->
        :error
    end
  end

  # "you see: - axe - small pouch": the items on the ground here.
  defp look(rows, actor),
    do: Enum.join(["you see:" | Enum.map(Facts.perceives(rows, actor).items, &"- #{&1}")], " ")

  # Checks a command against the facts: `{:ok, facts, reply}` or `{:refused, reason}`.
  defp check(rows, actor, {:pick_up, word}) do
    case Facts.resolve(rows, Facts.perceived(rows, actor).ground, word) do
      nil -> {:refused, "you see no #{word} here"}
      item -> {:ok, [at(item, actor)], "You pick up the #{Facts.name(rows, item)}."}
    end
  end

  defp check(rows, actor, {:buy, item_word, npc_word}) do
    case Facts.resolve(rows, Facts.perceived(rows, actor).people, npc_word) do
      nil -> {:refused, "you see no #{npc_word} here"}
      npc -> buy_check(rows, {actor, npc}, item_word)
    end
  end

  defp check(rows, seller, {:offer, word}) do
    with {:ok, item} <- stocked(rows, seller, word),
         nil <- stock_refusal(rows, seller, item) do
      price = Facts.price(rows, seller, item)
      offer = %{"fact" => "offer", "seller" => seller, "item" => item, "copper" => price}

      {:ok, [offer],
       "#{Facts.name(rows, seller)} offers the #{Facts.name(rows, item)} for #{price} copper."}
    else
      :unknown -> {:refused, "#{Facts.name(rows, seller)} has no #{word}"}
      refused -> refused
    end
  end

  defp buy_check(rows, {actor, npc}, word) do
    with {:ok, item} <- stocked(rows, npc, word),
         nil <- stock_refusal(rows, npc, item),
         price = Facts.price(rows, npc, item),
         nil <- coin_refusal(Facts.purse(rows, actor), price) do
      sale = {actor, npc, item, price}
      {:ok, sale_facts(rows, sale), bought(rows, sale)}
    else
      :unknown -> {:refused, "you see no #{word} here"}
      refused -> refused
    end
  end

  # The item word resolves against the stock of the seller and what the
  # seller sells, so a sold-out item is refused for no stock.
  defp stocked(rows, seller, word) do
    case Facts.resolve(rows, Facts.inventory(rows, seller), word) ||
           Facts.resolve(rows, Facts.sold(rows, seller), word) do
      nil -> :unknown
      item -> {:ok, item}
    end
  end

  defp coin_refusal(copper, price) when copper < price, do: {:refused, "you have too little coin"}
  defp coin_refusal(_copper, _price), do: nil

  # nil when `seller` has `item` in stock and sells it, else the refusal.
  defp stock_refusal(rows, seller, item) do
    cond do
      item not in Facts.inventory(rows, seller) ->
        {:refused, "#{Facts.name(rows, seller)} has no #{Facts.name(rows, item)}"}

      Facts.price(rows, seller, item) == nil ->
        {:refused, "#{Facts.name(rows, seller)} does not sell #{Facts.name(rows, item)}"}

      true ->
        nil
    end
  end

  # The facts of a sale: the item goes to the buyer, or is gone when served,
  # and the price moves from the buyer to the seller.
  defp sale_facts(rows, {buyer, seller, item, price}) do
    to = if Facts.served?(rows, seller, item), do: "gone", else: buyer

    [
      at(item, to),
      %{"fact" => "purse", "who" => buyer, "copper" => Facts.purse(rows, buyer) - price},
      %{"fact" => "purse", "who" => seller, "copper" => Facts.purse(rows, seller) + price}
    ]
  end

  defp bought(rows, {_buyer, seller, item, price}),
    do:
      "You buy the #{Facts.name(rows, item)} from #{Facts.name(rows, seller)} for #{price} copper."

  defp outcome({session_id, rows}, {actor, _input}, {:ok, facts, reply}) do
    new = Enum.map(facts, &%{kind: @fact, tick: Facts.tick(rows) + 1, actor: actor, payload: &1})
    {{:ok, reply}, append(session_id, rows, new)}
  end

  defp outcome({session_id, rows}, {actor, input}, {:refused, reason}) do
    refusal = %{
      kind: @refusal,
      tick: Facts.tick(rows),
      actor: actor,
      payload: %{"actor" => actor, "input" => input, "reason" => reason}
    }

    {{:refused, "The engine refuses: #{reason}."}, append(session_id, rows, [refusal])}
  end

  # Inserts new rows and returns the ledger with them.
  defp append(session_id, rows, new) do
    Enum.each(new, fn row ->
      %SessionEvent{player_aware: false}
      |> SessionEvent.changeset(Map.put(row, :game_session_id, session_id))
      |> Repo.insert!()
    end)

    rows ++ new
  end

  defp at(item, place), do: %{"fact" => "at", "thing" => item, "place" => place}
end
