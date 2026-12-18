defmodule TalesForge.Game.Chronicle do
  @moduledoc """
  Goods and coin as a typed MUD on an append-only chronicle (decision 0025,
  facts first, prose after). Since #920 the chronicle is the only store of the
  live game's inventory, stock and purses. The chronicle itself calls no LLM and
  no Jev: `TalesForge.Game.Chronicle.Talk` puts words on top of it.

  The chronicle is the session's `session_events` rows of kind `chronicle.fact` and
  `chronicle.refusal`, in `seq` order. `decide/2` decides a request on rows,
  with no database. A slash command or `Game.Instance` reads the rows from
  Postgres and appends the new rows at once (`run/2`, `ask/3`). A turn loads
  the rows one time, books its requests on its conn
  (`TalesForge.Game.Turn.State.book/2`), and writes the new rows once, in
  the transaction that writes the turn row (#930). The starting facts are written once: when the session starts,
  and when an NPC joins (the `:start` request at the start of each turn).
  The play sheet's `"inventory"` and `"coins"` come from the chronicle
  (`put_goods/2`).

  Since #947 (decision 0037) the chronicle also holds the places of the world
  (`place` facts) and moves characters. `/go <place>` books a `move` fact and
  an `at` fact, and `/go` is the only way a character changes place. After
  the chronicle books a `move` fact, `Move.follow/3` copies the new
  place to the stored places and advances the world clock.

  A fact payload is one of:

    * `%{"fact" => "thing", "id" => id, "name" => name, "kind" => "item" | "person" | "container"}`,
      with an optional `"copper_value"` for an item.
    * `%{"fact" => "at", "thing" => id, "place" => holder, "quantity" => n}`: where
      a thing is (#990). Every item and person is in exactly one place in an
      object tree. The holder of a person is a place id. The holder of an item
      or a container is a place id (on the ground of that room), a container
      id, a person id (carried or worn) or `"gone"` (eaten or used up). An item
      `at` fact with a `"quantity"` sets how many of the item are at that
      holder; without one, it moves the whole thing (1) there.
    * `%{"fact" => "open" | "closed" | "locked" | "unlocked", "thing" => id}`: the
      state of a container. A container with no such fact is open and unlocked
      (`TalesForge.Game.Chronicle.Containers`).
    * `%{"fact" => "hidden", "thing" => id}` and
      `%{"fact" => "revealed", "thing" => id, "who" => id}`: a thing out of
      sight, until it is revealed to the person
      (`TalesForge.Game.Chronicle.Containers.Sight`, #1009).
    * `%{"fact" => "knows", "who" => id, "person" => id}`: the person `who`
      knows the name of `person` (#1023). Until then `who` sees `person` by
      appearance (`TalesForge.Game.Chronicle.Names`).
    * `%{"fact" => "stock_in", "seller" => id, "container" => id}`: the stock
      container of a seller. The seller's stock is in that container.
    * `%{"fact" => "owns", "owner" => id, "container" => id}`: the person owns
      the container (#1001). Others take nothing from it, as from a seller's
      stock container.
    * `%{"fact" => "purse", "who" => id, "copper" => copper}`: the purse after a change.
      The purse is stored in copper and shown as gold, silver and copper.
    * `%{"fact" => "price", "seller" => id, "item" => id, "copper" => copper}`
    * `%{"fact" => "buys", "buyer" => id, "items" => ids}`: all the buyer buys.
      A buyer with no `buys` fact buys any item.
    * `%{"fact" => "served", "seller" => id, "item" => id}`: the buyer eats or drinks it on the spot.
    * `%{"fact" => "offer", "seller" => id, "to" => id, "item" => id, "quantity" => n,
      "copper" => copper}`: a seller offers goods to a listener at a price (#915).
      It is an open offer until an `offer` fact with `"open" => false` closes
      it, or a newer offer to the same listener replaces it. Nothing moves.
    * `%{"fact" => "spend", "who" => id, "to" => id | nil, "copper" => copper, "why" => text}`:
      the engine charged a cost.
    * `%{"fact" => "said", "speaker" => id, "listener" => id | nil, "words" => text}`:
      the speaker said the words to the listener (`/say`, #964). For words to
      the room, the listener is the person who answers, or nil when nobody
      answers (#1010, #1015).
    * `%{"fact" => "traits", "who" => id, "occupation" => text, "extraversion" => n,
      "agreeableness" => n}`: the occupation and the social traits of a
      person, from its definition (#1010).
    * `%{"fact" => "started"}`: the chronicle started from its characters
      (`TalesForge.Game.Chronicle.Start`).

  A refusal payload is `%{"actor" => id, "input" => text, "reason" => reason}`.

  Inventory, purse and the game time tick come from the facts. An accepted
  command appends its facts and uses one tick. A refusal appends a refusal
  fact, moves nothing and uses no tick. `/look` reads the facts and appends
  nothing.

  The commands are `/look`, `/leads`, `/pick up`, `/buy <item> from <npc>`,
  `/sell <item> to <npc>`, `/drop <item>`, `/give <item> to <person>`,
  `/give <amount> to <person>`, `/offer <item>`, `/accept`, `/decline`,
  `/ask <person> about <hook>` and `/say <words> [to <person>]` (shortcut
  `'<words>`). Each is a module of
  `TalesForge.Game.Chronicle.Commands` that declares its grammar (#937).
  `/pick up`, `/buy`, `/sell`, `/drop` and `/give` take a number before the
  item (`/drop 2 arrows`) to move part of a stack, or move the whole stack.

  A known verb with a missing or unclear argument (`/sell`, `/sell axe`,
  `/ask brenna`) is not a refusal. `ask/3` replies
  `{:clarify, %{verb, argument, problem, given}}`, books nothing and uses no
  tick. An unknown verb is still the refusal "unknown command".
  """

  import Ecto.Query

  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Containers.Sight
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Move
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Offers
  alias TalesForge.Game.Chronicle.Start
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo

  @fact "chronicle.fact"
  @refusal "chronicle.refusal"

  @typedoc "A chronicle row (`t:TalesForge.Game.Chronicle.Facts.row/0`)."
  @type row :: Facts.row()

  @doc "The session's chronicle rows, oldest first."
  @spec load(Ecto.UUID.t()) :: [row()]
  def load(session_id) do
    Repo.all(
      from e in SessionEvent,
        where: e.game_session_id == ^session_id and e.kind in [@fact, @refusal],
        order_by: fragment("seq"),
        select: %{kind: e.kind, tick: e.tick, actor: e.actor, payload: e.payload}
    )
  end

  @doc "Appends the facts `facts` at tick 0, and returns the chronicle with them."
  @spec seed(Ecto.UUID.t(), [row()], [map()]) :: [row()]
  def seed(session_id, rows, facts), do: append(session_id, rows, rows(facts))

  @doc "The chronicle rows of the facts `facts` at tick 0, with no database."
  @spec rows([map()]) :: [row()]
  def rows(facts), do: Enum.map(facts, &%{kind: @fact, tick: 0, actor: nil, payload: &1})

  @doc "The `seq` of the session's last chronicle row, or nil when it has none."
  @spec last_seq(Ecto.UUID.t()) :: integer() | nil
  def last_seq(session_id) do
    Repo.one(
      from e in SessionEvent,
        where: e.game_session_id == ^session_id and e.kind in [@fact, @refusal],
        select: max(fragment("seq"))
    )
  end

  @doc """
  Answers one chronicle `request` of the session `session_id` on its chronicle as
  Postgres has it, and returns the reply (`ask/3`). The chronicle is the only
  store of inventory, stock and purse (#920).
  """
  @spec run(Ecto.UUID.t(), term()) :: term()
  def run(session_id, request) do
    {reply, _rows} = ask(session_id, load(session_id), request)
    reply
  end

  @doc """
  Answers one chronicle `request` of `Game.Instance` on the chronicle `rows`, and
  returns `{reply, rows}`:

    * `{:command, %Command{}}`: runs one `Command`
      (`TalesForge.Game.Chronicle.Command`). The slash parser and the
      free-text read build it. Speech or free text for Jev
      (`TalesForge.Game.Chronicle.Talk`) changes nothing.
    * `{:resolve, %Command{}}`: as `:command`, but replies `{reply, rows}`
      with the new chronicle rows of the command, for the narration.
    * `{:offer_lead, actor, character, hook}`: the NPC `actor` offers the hook
      `hook` to the player character `character` (#899).
    * `{:spend, actor, copper, payee, why}`: the engine charges `copper` to
      the purse of `actor`, paid to `payee` (a person id, or nil).
    * `{:earn, actor, copper, why}`: the engine pays `copper` to `actor`, for
      example a wage.
    * `{:reveal, actor, thing, who}`: the NPC `actor` shows or tells of the
      hidden thing `thing` to `who`, and `who` sees it from now on (#1009).
    * `{:know, who, person}`: `who` hears the name of `person` and knows it
      from now on (#1023).
    * `{:refuse, actor, input, reason}`: the engine refuses a goods action
      that has no chronicle command (#920). Nothing moves.
    * `:start`: appends the starting facts of the session's characters that
      the chronicle does not know yet, at tick 0 (`Start.facts/2`).
    * `{:seed, facts}`: appends starting facts at tick 0 and replies the chronicle.
    * `:chronicle`: replies the chronicle.
    * `{:allowed, actor}`: replies the commands `actor` can use now.
  """
  @spec ask(Ecto.UUID.t(), [row()], term()) :: {term(), [row()]}
  def ask(session_id, rows, :start),
    do: ask(session_id, rows, {:seed, Start.facts(session_id, rows)})

  def ask(session_id, rows, {:seed, facts}) do
    rows = seed(session_id, rows, facts)
    {rows, rows}
  end

  def ask(session_id, rows, {kind, %Command{verb: verb} = command})
      when kind in [:command, :resolve] and verb in [:go, :look] do
    opts = world_opts(session_id, rows, command.actor)

    case Commands.check(rows, command, opts) do
      {:walk, pos, reply} ->
        Move.save_position(session_id, command.actor, pos)
        outcome = {:ok, reply}
        {if(kind == :resolve, do: {outcome, []}, else: outcome), rows}

      result ->
        {reply, new} = Commands.booked(rows, command, result)
        rows = append(session_id, rows, new)
        Move.follow(session_id, rows, new)
        {if(kind == :resolve, do: {reply, new}, else: reply), rows}
    end
  end

  def ask(session_id, rows, request) do
    {reply, new} = decide(rows, request)
    rows = append(session_id, rows, new)
    # A booked move (#947): the stored places follow the chronicle.
    Move.follow(session_id, rows, new)
    {reply, rows}
  end

  defp world_opts(session_id, rows, actor) do
    case Move.world_for(session_id, actor, Facts.place(rows, actor)) do
      {world, pos_key} -> [world: world, pos_key: pos_key]
      nil -> []
    end
  end

  @doc """
  Decides one chronicle `request` on the chronicle `rows`, with no database
  (#930). Returns `{reply, new_rows}`: the reply and the rows the request
  adds, in order. The requests are those of `ask/3`, except `:start` and
  `{:seed, facts}`, which read the session's characters. A turn books its
  requests with `TalesForge.Game.Turn.State.book/2`.
  """
  @spec decide([row()], term()) :: {term(), [row()]}
  def decide(rows, {:command, %Command{} = command}), do: Commands.run(rows, command)

  def decide(rows, {:resolve, %Command{} = command}) do
    {reply, new} = decide(rows, {:command, command})
    {{reply, new}, new}
  end

  def decide(rows, {:offer_lead, actor, character, hook}) do
    command = %Command{
      verb: :offer_lead,
      actor: actor,
      who: character,
      about: hook,
      input: "offer_lead #{hook}",
      offerable: Allowed.offerable(rows, actor, character)
    }

    Commands.booked(rows, command, Commands.OfferLead.run(rows, actor, command))
  end

  def decide(rows, {:spend, actor, copper, payee, why}) do
    input = "spend #{copper} copper"
    Commands.booked(rows, {actor, input}, Commands.spend(rows, {actor, copper, payee, why}))
  end

  def decide(rows, {:earn, actor, copper, why}),
    do: Commands.booked(rows, {actor, "earn"}, Commands.earn(rows, {actor, copper, why}))

  def decide(rows, {:reveal, actor, thing, who}),
    do: Commands.booked(rows, {actor, "reveal"}, Sight.reveal(thing, who))

  def decide(rows, {:know, who, person}),
    do: Commands.booked(rows, {who, "know"}, Names.know(rows, who, person))

  def decide(rows, {:refuse, actor, input, reason}),
    do: Commands.booked(rows, {actor, input}, {:refused, reason})

  def decide(rows, :chronicle), do: {rows, []}
  def decide(rows, {:allowed, actor}), do: {Allowed.allowed(rows, actor), []}

  @doc "The game time tick (`TalesForge.Game.Chronicle.Facts.tick/1`)."
  @spec tick([row()]) :: integer()
  defdelegate tick(rows), to: Facts

  @doc "The items `who` carries, with their quantities (`TalesForge.Game.Chronicle.Facts.inventory/2`)."
  @spec inventory([row()], String.t()) :: [Facts.stack()]
  defdelegate inventory(rows, who), to: Facts

  @doc "The copper in the purse of `who` (`TalesForge.Game.Chronicle.Facts.purse/2`)."
  @spec purse([row()], String.t()) :: integer()
  defdelegate purse(rows, who), to: Facts

  @doc "The open offer to `listener`, or nil (`TalesForge.Game.Chronicle.Offers.open/2`)."
  @spec open_offer([row()], String.t()) :: Facts.offer() | nil
  defdelegate open_offer(rows, listener), to: Offers, as: :open

  # Inserts new rows and returns the chronicle with them.
  defp append(session_id, rows, new) do
    Enum.each(new, fn row ->
      %SessionEvent{player_aware: false}
      |> SessionEvent.changeset(Map.put(row, :game_session_id, session_id))
      |> Repo.insert!()
    end)

    rows ++ new
  end
end
