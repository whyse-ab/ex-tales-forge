defmodule TalesForge.Game.Ledger do
  @moduledoc """
  Goods and coin as a typed MUD on an append-only fact ledger (decision 0025,
  facts first, prose after). Since #920 the ledger is the only store of the
  live game's inventory, stock and purses. The ledger itself calls no LLM and
  no Jev: `TalesForge.Game.Ledger.Talk` puts words on top of it.

  The ledger is the session's `session_events` rows of kind `ledger.fact` and
  `ledger.refusal`, in `seq` order. `decide/2` decides a request on rows,
  with no database. A slash command or `Game.Instance` reads the rows from
  Postgres and appends the new rows at once (`run/2`, `ask/3`). A turn loads
  the rows one time, books its requests on its conn
  (`TalesForge.Game.Turn.State.book/2`), and writes the new rows once, in
  the transaction that writes the turn row (#930). The starting facts are written once: when the session starts,
  and when an NPC joins (the `:start` request at the start of each turn).
  The play sheet's `"inventory"` and `"coins"` come from the ledger
  (`put_goods/2`).

  Since #947 (decision 0037) the ledger also holds the places of the world
  (`place` facts) and moves characters. `/go <place>` books a `move` fact and
  an `at` fact, and `/go` is the only way a character changes place. After
  the ledger books a `move` fact, `Move.follow/2` copies the new
  place to the stored places and advances the world clock.

  A fact payload is one of:

    * `%{"fact" => "thing", "id" => id, "name" => name, "kind" => "item" | "person"}`,
      with an optional `"copper_value"` for an item.
    * `%{"fact" => "at", "thing" => id, "place" => place}`: where an item or a person is.
      The place of a person is a place id. The place of an item is a person id
      (the person carries it), `"ground"` (it lies on the ground of the place in
      `"in"`) or `"gone"` (eaten or used up). An item `at` fact with a
      `"quantity"` sets how many of the item are at that place; without one,
      it moves the whole item (1) there.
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
    * `%{"fact" => "started"}`: the ledger started from its characters
      (`TalesForge.Game.Ledger.Start`).

  A refusal payload is `%{"actor" => id, "input" => text, "reason" => reason}`.

  Inventory, purse and the game time tick come from the facts. An accepted
  command appends its facts and uses one tick. A refusal appends a refusal
  fact, moves nothing and uses no tick. `/look` reads the facts and appends
  nothing.

  The commands are `/look`, `/leads`, `/pick up`, `/buy <item> from <npc>`,
  `/sell <item> to <npc>`, `/drop <item>`, `/give <item> to <person>`,
  `/give <amount> to <person>`, `/offer <item>`, `/accept`, `/decline` and
  `/ask <person> about <hook>`. Each is a module of
  `TalesForge.Game.Ledger.Commands` that declares its grammar (#937).
  `/pick up`, `/buy`, `/sell`, `/drop` and `/give` take a number before the
  item (`/drop 2 arrows`) to move part of a stack, or move the whole stack.

  A known verb with a missing or unclear argument (`/sell`, `/sell axe`,
  `/ask brenna`) is not a refusal. `ask/3` replies
  `{:clarify, %{verb, argument, problem, given}}`, books nothing and uses no
  tick. An unknown verb is still the refusal "unknown command".
  """

  import Ecto.Query

  alias TalesForge.Game.Ledger.Allowed
  alias TalesForge.Game.Ledger.Commands
  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Ledger.Move
  alias TalesForge.Game.Ledger.Offers
  alias TalesForge.Game.Ledger.Start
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

  @doc "Appends the facts `facts` at tick 0, and returns the ledger with them."
  @spec seed(Ecto.UUID.t(), [row()], [map()]) :: [row()]
  def seed(session_id, rows, facts),
    do:
      append(session_id, rows, Enum.map(facts, &%{kind: @fact, tick: 0, actor: nil, payload: &1}))

  @doc "The `seq` of the session's last ledger row, or nil when it has none."
  @spec last_seq(Ecto.UUID.t()) :: integer() | nil
  def last_seq(session_id) do
    Repo.one(
      from e in SessionEvent,
        where: e.game_session_id == ^session_id and e.kind in [@fact, @refusal],
        select: max(fragment("seq"))
    )
  end

  @doc """
  Answers one ledger `request` of the session `session_id` on its ledger as
  Postgres has it, and returns the reply (`ask/3`). The ledger is the only
  store of inventory, stock and purse (#920).
  """
  @spec run(Ecto.UUID.t(), term()) :: term()
  def run(session_id, request) do
    {reply, _rows} = ask(session_id, load(session_id), request)
    reply
  end

  @doc """
  Answers one ledger `request` of `Game.Instance` on the ledger `rows`, and
  returns `{reply, rows}`:

    * `{:command, actor, input}`: runs one slash command of `actor`. Input that
      starts with no `/` is speech or free text for Jev
      (`TalesForge.Game.Ledger.Talk`) and changes nothing. A known verb with
      a missing or unclear argument replies `{:clarify, reason}`.
    * `{:resolve, actor, input}`: as `:command`, but replies `{reply, rows}`
      with the new ledger rows of the command, for the narration.
    * `{:offer_lead, actor, character, hook}`: the NPC `actor` offers the hook
      `hook` to the player character `character` (#899).
    * `{:spend, actor, copper, payee, why}`: the engine charges `copper` to
      the purse of `actor`, paid to `payee` (a person id, or nil).
    * `{:earn, actor, copper, why}`: the engine pays `copper` to `actor`, for
      example a wage.
    * `{:refuse, actor, input, reason}`: the engine refuses a goods action
      that has no ledger command (#920). Nothing moves.
    * `:start`: appends the starting facts of the session's characters that
      the ledger does not know yet, at tick 0 (`Start.facts/2`).
    * `{:seed, facts}`: appends starting facts at tick 0 and replies the ledger.
    * `:ledger`: replies the ledger.
    * `{:allowed, actor}`: replies the commands `actor` can use now.
  """
  @spec ask(Ecto.UUID.t(), [row()], term()) :: {term(), [row()]}
  def ask(session_id, rows, :start),
    do: ask(session_id, rows, {:seed, Start.facts(session_id, rows)})

  def ask(session_id, rows, {:seed, facts}) do
    rows = seed(session_id, rows, facts)
    {rows, rows}
  end

  def ask(session_id, rows, request) do
    {reply, new} = decide(rows, request)
    rows = append(session_id, rows, new)
    # A booked move (#947): the stored places follow the ledger.
    Move.follow(session_id, rows, new)
    {reply, rows}
  end

  @doc """
  Decides one ledger `request` on the ledger `rows`, with no database
  (#930). Returns `{reply, new_rows}`: the reply and the rows the request
  adds, in order. The requests are those of `ask/3`, except `:start` and
  `{:seed, facts}`, which read the session's characters. A turn books its
  requests with `TalesForge.Game.Turn.State.book/2`.
  """
  @spec decide([row()], term()) :: {term(), [row()]}
  def decide(rows, {:command, actor, "/" <> _ = input}) do
    case Commands.parse(input) do
      {:ok, {command, args}} ->
        Commands.booked(rows, {actor, input}, command.run(rows, actor, args))

      {:clarify, reason} ->
        {{:clarify, reason}, []}

      :error ->
        Commands.booked(rows, {actor, input}, {:refused, "unknown command"})
    end
  end

  def decide(_rows, {:command, _actor, _input}),
    do: {{:error, "Only a slash command goes to the engine."}, []}

  def decide(rows, {:resolve, actor, input}) do
    {reply, new} = decide(rows, {:command, actor, input})
    {{reply, new}, new}
  end

  def decide(rows, {:offer_lead, actor, character, hook}) do
    args = %{
      hook: hook,
      character: character,
      offerable: Allowed.offerable(rows, actor, character)
    }

    Commands.booked(
      rows,
      {actor, "offer_lead #{hook}"},
      Commands.OfferLead.run(rows, actor, args)
    )
  end

  def decide(rows, {:spend, actor, copper, payee, why}) do
    input = "spend #{copper} copper"
    Commands.booked(rows, {actor, input}, Commands.spend(rows, {actor, copper, payee, why}))
  end

  def decide(rows, {:earn, actor, copper, why}),
    do: Commands.booked(rows, {actor, "earn"}, Commands.earn(rows, {actor, copper, why}))

  def decide(rows, {:refuse, actor, input, reason}),
    do: Commands.booked(rows, {actor, input}, {:refused, reason})

  def decide(rows, :ledger), do: {rows, []}
  def decide(rows, {:allowed, actor}), do: {Allowed.allowed(rows, actor), []}

  @doc "The game time tick (`TalesForge.Game.Ledger.Facts.tick/1`)."
  @spec tick([row()]) :: integer()
  defdelegate tick(rows), to: Facts

  @doc "The items `who` carries, with their quantities (`TalesForge.Game.Ledger.Facts.inventory/2`)."
  @spec inventory([row()], String.t()) :: [Facts.stack()]
  defdelegate inventory(rows, who), to: Facts

  @doc "The copper in the purse of `who` (`TalesForge.Game.Ledger.Facts.purse/2`)."
  @spec purse([row()], String.t()) :: integer()
  defdelegate purse(rows, who), to: Facts

  @doc "The open offer to `listener`, or nil (`TalesForge.Game.Ledger.Offers.open/2`)."
  @spec open_offer([row()], String.t()) :: Facts.offer() | nil
  defdelegate open_offer(rows, listener), to: Offers, as: :open

  # Inserts new rows and returns the ledger with them.
  defp append(session_id, rows, new) do
    Enum.each(new, fn row ->
      %SessionEvent{player_aware: false}
      |> SessionEvent.changeset(Map.put(row, :game_session_id, session_id))
      |> Repo.insert!()
    end)

    rows ++ new
  end
end
