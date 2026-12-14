defmodule TalesForge.Game.Ledger do
  @moduledoc """
  Spike #914 and issue #922 (decision 0025, facts first, prose after): goods
  and coin as a typed MUD on an append-only fact ledger. The ledger itself
  calls no LLM and no Jev: `TalesForge.Game.Ledger.Talk` (#915) puts words
  on top of it.

  The ledger is the session's `session_events` rows of kind `ledger.fact` and
  `ledger.refusal`, in `seq` order. `TalesForge.Game.Instance` holds them in
  memory and loads them from Postgres when it starts.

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

  The commands are `/look`, `/pick up`, `/buy <item> from <npc>`,
  `/sell <item> to <npc>`, `/drop <item>`, `/give <item> to <person>`,
  `/give <amount> to <person>`, `/offer <item>`, `/accept` and `/decline`.
  `/pick up`, `/buy`, `/sell`, `/drop` and `/give` take a number before the
  item (`/drop 2 arrows`) to move part of a stack, or move the whole stack.
  """

  import Ecto.Query

  alias TalesForge.Game.Ledger.Allowed
  alias TalesForge.Game.Ledger.Commands
  alias TalesForge.Game.Ledger.Facts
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
    * `{:spend, actor, copper, payee, why}`: the engine charges `copper` to
      the purse of `actor`, paid to `payee` (a person id, or nil).
    * `{:start, facts}`: appends the starting facts of the session at tick 0.
    * `{:seed, facts}`: appends starting facts at tick 0 and replies the ledger.
    * `:ledger`: replies the ledger.
    * `{:allowed, actor}`: replies the commands `actor` can use now.
  """
  @spec ask(Ecto.UUID.t(), [row()], term()) :: {term(), [row()]}
  def ask(session_id, rows, {:command, actor, "/" <> _ = input}) do
    case Commands.parse(input) do
      {:ok, :look} ->
        {{:ok, Commands.look(rows, actor)}, rows}

      {:ok, command} ->
        outcome({session_id, rows}, {actor, input}, Commands.check(rows, actor, command))

      :error ->
        outcome({session_id, rows}, {actor, input}, {:refused, "unknown command"})
    end
  end

  def ask(_session_id, rows, {:command, _actor, _input}),
    do: {{:error, "Only a slash command goes to the engine."}, rows}

  def ask(session_id, rows, {:resolve, actor, input}) do
    {reply, all} = ask(session_id, rows, {:command, actor, input})
    {{reply, Enum.drop(all, length(rows))}, all}
  end

  def ask(session_id, rows, {:spend, actor, copper, payee, why}) do
    input = "spend #{copper} copper"
    outcome({session_id, rows}, {actor, input}, Commands.spend(rows, {actor, copper, payee, why}))
  end

  def ask(session_id, rows, {kind, facts}) when kind in [:seed, :start] do
    rows = seed(session_id, rows, facts)
    {rows, rows}
  end

  def ask(_session_id, rows, :ledger), do: {rows, rows}
  def ask(_session_id, rows, {:allowed, actor}), do: {Allowed.allowed(rows, actor), rows}

  @doc "The starting facts that `rows` of `session_id` still lacks (`Start.facts/2`)."
  @spec starting(Ecto.UUID.t(), [row()]) :: [map()]
  defdelegate starting(session_id, rows), to: Start, as: :facts

  @doc "The game time tick (`TalesForge.Game.Ledger.Facts.tick/1`)."
  @spec tick([row()]) :: integer()
  defdelegate tick(rows), to: Facts

  @doc "The items `who` carries, with their quantities (`TalesForge.Game.Ledger.Facts.inventory/2`)."
  @spec inventory([row()], String.t()) :: [Facts.stack()]
  defdelegate inventory(rows, who), to: Facts

  @doc "The copper in the purse of `who` (`TalesForge.Game.Ledger.Facts.purse/2`)."
  @spec purse([row()], String.t()) :: integer()
  defdelegate purse(rows, who), to: Facts

  @doc "The open offer to `listener`, or nil (`TalesForge.Game.Ledger.Allowed.open_offer/2`)."
  @spec open_offer([row()], String.t()) :: Facts.offer() | nil
  defdelegate open_offer(rows, listener), to: Allowed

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
end
