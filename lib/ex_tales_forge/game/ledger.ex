defmodule TalesForge.Game.Ledger do
  @moduledoc """
  Spike #914 (decision 0025, facts first, prose after): stew trade as a typed
  MUD on an append-only fact ledger, with no LLM and no Jev.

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

  A refusal payload is `%{"actor" => id, "input" => text, "reason" => reason}`.

  Inventory, purse and the game time tick come from the facts. An accepted
  command appends its facts and uses one tick. A refusal appends a refusal
  fact, moves nothing and uses no tick. `/look` reads the facts and appends
  nothing.

  The spike stays off until the live game loop uses it (#915, #916): nothing
  outside tests calls it.
  """

  import Ecto.Query

  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo

  @fact "ledger.fact"
  @refusal "ledger.refusal"

  @typedoc "A ledger row: `kind` is `ledger.fact` or `ledger.refusal`, `tick` its game time tick."
  @type row :: %{kind: String.t(), tick: integer(), actor: String.t() | nil, payload: map()}

  @typedoc "One verb a character can use now, with its valid targets as command text."
  @type allowed :: %{verb: String.t(), targets: [String.t()]}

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
      starts with no `/` is speech or free text for Jev (#915) and changes
      nothing.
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

  def ask(session_id, rows, {:seed, facts}) do
    rows = seed(session_id, rows, facts)
    {rows, rows}
  end

  def ask(_session_id, rows, :ledger), do: {rows, rows}
  def ask(_session_id, rows, {:allowed, actor}), do: {allowed(rows, actor), rows}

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
      %{verb: "/buy", targets: buy_targets(rows, actor, seen.people)}
    ]
    |> Enum.reject(&(&1.verb != "/look" and &1.targets == []))
  end

  # The command of a slash input, or :error.
  defp parse(input) do
    case input |> String.downcase() |> String.split() do
      ["/look"] -> {:ok, :look}
      ["/pick", "up" | [_ | _] = item] -> {:ok, {:pick_up, Enum.join(item, " ")}}
      ["/buy" | rest] -> buy(rest)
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
  defp look(rows, actor) do
    names = Enum.map(perceived(rows, actor).ground, &name(rows, &1))
    Enum.join(["you see:" | Enum.map(names, &"- #{&1}")], " ")
  end

  # What `actor` perceives: the items on the ground at its place, and the
  # other people at its place.
  defp perceived(rows, actor) do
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

  # Checks a command against the facts: `{:ok, facts, reply}` or `{:refused, reason}`.
  defp check(rows, actor, {:pick_up, word}) do
    case resolve(rows, perceived(rows, actor).ground, word) do
      nil -> {:refused, "you see no #{word} here"}
      item -> {:ok, [at(item, actor)], "You pick up the #{name(rows, item)}."}
    end
  end

  defp check(rows, actor, {:buy, item_word, npc_word}) do
    case resolve(rows, perceived(rows, actor).people, npc_word) do
      nil -> {:refused, "you see no #{npc_word} here"}
      npc -> buy_check(rows, {actor, npc}, item_word)
    end
  end

  # The item word resolves against the stock of the seller and what the
  # seller sells, so a sold-out item is refused for no stock.
  defp buy_check(rows, {actor, npc}, word) do
    stock = inventory(rows, npc)

    case resolve(rows, stock, word) || resolve(rows, sold(rows, npc), word) do
      nil -> {:refused, "you see no #{word} here"}
      item -> sale_check(rows, {actor, npc}, {item, stock})
    end
  end

  defp sale_check(rows, {actor, npc}, {item, stock}) do
    price = price(rows, npc, item)

    refusal =
      cond do
        item not in stock -> "#{name(rows, npc)} has no #{name(rows, item)}"
        price == nil -> "#{name(rows, npc)} does not sell #{name(rows, item)}"
        purse(rows, actor) < price -> "you have too little coin"
        true -> nil
      end

    if refusal do
      {:refused, refusal}
    else
      sale = {actor, npc, item, price}
      {:ok, sale_facts(rows, sale), bought(rows, sale)}
    end
  end

  # The facts of a sale: the item goes to the buyer, or is gone when served,
  # and the price moves from the buyer to the seller.
  defp sale_facts(rows, {buyer, seller, item, price}) do
    to = if served?(rows, seller, item), do: "gone", else: buyer

    [
      at(item, to),
      %{"fact" => "purse", "who" => buyer, "copper" => purse(rows, buyer) - price},
      %{"fact" => "purse", "who" => seller, "copper" => purse(rows, seller) + price}
    ]
  end

  defp bought(rows, {_buyer, seller, item, price}),
    do: "You buy the #{name(rows, item)} from #{name(rows, seller)} for #{price} copper."

  defp outcome({session_id, rows}, {actor, _input}, {:ok, facts, reply}) do
    new = Enum.map(facts, &%{kind: @fact, tick: tick(rows) + 1, actor: actor, payload: &1})
    {{:ok, reply}, append(session_id, rows, new)}
  end

  defp outcome({session_id, rows}, {actor, input}, {:refused, reason}) do
    refusal = %{
      kind: @refusal,
      tick: tick(rows),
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

  # The things the ledger knows, by id, in the order they were added.
  defp things(rows),
    do: rows |> facts("thing") |> Enum.map(&{&1["id"], &1}) |> Enum.uniq_by(&elem(&1, 0))

  defp items(rows), do: for({id, %{"kind" => "item"}} <- things(rows), do: id)

  defp name(rows, id) do
    case List.keyfind(things(rows), id, 0) do
      {_, %{"name" => name}} -> name
      nil -> id
    end
  end

  defp last_at(rows, thing) do
    rows |> facts("at") |> Enum.filter(&(&1["thing"] == thing)) |> List.last()
  end

  # Where a thing is now: the place of its last `at` fact, nil when it has none.
  defp place(rows, thing), do: (last_at(rows, thing) || %{}) |> Map.get("place")

  defp sold(rows, npc),
    do: for(%{"seller" => ^npc, "item" => item} <- facts(rows, "price"), do: item)

  defp price(rows, npc, item) do
    rows
    |> facts("price")
    |> Enum.filter(&(&1["seller"] == npc and &1["item"] == item))
    |> List.last(%{})
    |> Map.get("copper")
  end

  defp served?(rows, npc, item),
    do: Enum.any?(facts(rows, "served"), &(&1["seller"] == npc and &1["item"] == item))

  # The id in `ids` whose name or id is `word`, or nil. Only these ids resolve.
  defp resolve(rows, ids, word) do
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
