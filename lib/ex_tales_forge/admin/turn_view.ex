defmodule TalesForge.Admin.TurnView do
  @moduledoc """
  The read-only turn view (card A1, #812): everything stored about one turn of
  one game session, keyed by turn number.

  It reads `turns` (player text, GM narrative, mechanical resolution), the
  `turn.intent` row in `ai_calls` (the Jev read), `turn_records` (the GM prompt
  and the characters' purses, stored since A1b, #805), and the session events
  `gm_reasoning` (the GM's raw reply), `turn.outcome` (what moved),
  `player.false_premise` and `turn.prose_mismatch` (rules fired).

  Since A1b every event of a turn carries the turn number. An older event can
  carry only a world tick, and several turns can share one tick. Such an event
  is shown on each turn at its tick and marked `by_tick: true`. The ticks come
  from the events tied to the turn, so a turn with no tied event (no outcome
  and no `gm_reasoning` with a turn number) shows no "by tick" data. Data that
  was not stored is nil, so the page can mark it as missing.
  """

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Repo
  alias TalesForge.Schemas.{AICall, SessionEvent, Turn}
  alias TalesForge.TurnRecords

  @outcome "turn.outcome"
  @reasoning "gm_reasoning"
  @rule_kinds ~w(player.false_premise turn.prose_mismatch)
  @kinds [@outcome, @reasoning | @rule_kinds]

  @typedoc "An event payload with the mark for an event tied only to a tick."
  @type tied :: %{payload: map(), by_tick: boolean()}

  @typedoc "A premise or prose finding stored as an event."
  @type rule :: %{kind: String.t(), payload: map(), by_tick: boolean()}

  @typedoc "A character at the turn's place, from the stored purses."
  @type present :: %{
          slug: String.t(),
          name: String.t(),
          coins: map() | nil,
          controller: String.t() | nil,
          linked: boolean()
        }

  @typedoc "Everything stored about one turn. A nil part was not stored."
  @type t :: %{
          turn: Turn.t(),
          intent: map() | nil,
          record: TalesForge.Schemas.TurnRecord.t() | nil,
          gm_prompt: [map()] | nil,
          purses: map() | nil,
          gm_reply: tied() | nil,
          outcome: tied() | nil,
          rules: [rule()],
          place: %{id: String.t(), name: String.t()} | nil,
          present: [present()]
        }

  @doc """
  The stored data of turn `number` in `session`, or nil when the session has
  no such turn.
  """
  @spec load(TalesForge.Schemas.GameSession.t(), pos_integer()) :: t() | nil
  def load(session, number) do
    case Repo.get_by(Turn, game_session_id: session.id, turn_number: number) do
      nil -> nil
      turn -> build(session, turn)
    end
  end

  @doc "The highest turn number of `session`, or 0 when it has no turn."
  @spec last_number(TalesForge.Schemas.GameSession.t()) :: non_neg_integer()
  def last_number(session) do
    Turn
    |> where([t], t.game_session_id == ^session.id)
    |> select([t], max(t.turn_number))
    |> Repo.one()
    |> Kernel.||(0)
  end

  defp build(session, turn) do
    events = tied_events(session.id, turn.turn_number)
    record = TurnRecords.get(session.id, turn.turn_number)
    outcome = one(events, @outcome)
    place = place(session, outcome)

    %{
      turn: turn,
      intent: intent(session.id, turn.turn_number),
      record: record,
      gm_prompt: gm_prompt(record),
      purses: purses(record),
      gm_reply: one(events, @reasoning),
      outcome: outcome,
      rules: rules(events),
      place: place,
      present: present(session.id, record, place)
    }
  end

  # --- events -------------------------------------------------------------------

  # The events of the kinds this view shows that belong to the turn, or that
  # are tied only to the tick of the turn. Each gets `by_tick`.
  defp tied_events(session_id, number) do
    events = session_events(session_id)
    mine = Enum.filter(events, &(event_turn(&1) == number))
    ticks = mine |> Enum.map(& &1.tick) |> Enum.uniq()
    loose = for e <- events, is_nil(event_turn(e)), e.tick in ticks, do: e

    Enum.map(mine, &tied(&1, false)) ++ Enum.map(loose, &tied(&1, true))
  end

  defp session_events(session_id) do
    SessionEvent
    |> where([e], e.game_session_id == ^session_id and e.kind in ^@kinds)
    |> order_by([e], asc: e.inserted_at, asc: e.id)
    |> Repo.all()
  end

  defp tied(event, by_tick) do
    %{kind: event.kind, payload: event.payload || %{}, by_tick: by_tick}
  end

  # The turn number of an event: the column (since A1b), else the payload of a
  # `gm_reasoning` event, else nil (tied only to a tick).
  defp event_turn(%SessionEvent{turn_number: n}) when is_integer(n), do: n
  defp event_turn(%SessionEvent{payload: %{"turn_number" => n}}) when is_integer(n), do: n
  defp event_turn(_event), do: nil

  # The newest event of `kind` among the turn's events: one tied to the turn
  # before one tied only to a tick.
  defp one(events, kind) do
    events
    |> Enum.filter(&(&1.kind == kind))
    |> Enum.reverse()
    |> Enum.sort_by(& &1.by_tick)
    |> List.first()
    |> case do
      nil -> nil
      event -> Map.take(event, [:payload, :by_tick])
    end
  end

  defp rules(events) do
    for e <- events, e.kind in @rule_kinds, do: Map.take(e, [:kind, :payload, :by_tick])
  end

  # --- Jev read -----------------------------------------------------------------

  # The newest `turn.intent` row of the turn.
  defp intent(session_id, number) do
    AICall
    |> where(
      [c],
      c.game_session_id == ^session_id and c.purpose == "turn.intent" and
        c.turn_number == ^number
    )
    |> order_by([c], desc: c.inserted_at)
    |> limit(1)
    |> select([c], c.meta)
    |> Repo.one()
  end

  # --- turn record --------------------------------------------------------------

  defp gm_prompt(%{gm_prompt: %{"messages" => [_ | _] = messages}}), do: messages
  defp gm_prompt(_record), do: nil

  defp purses(%{npc_purses: purses}) when is_map(purses) and map_size(purses) > 0, do: purses
  defp purses(_record), do: nil

  # --- place and characters present ---------------------------------------------

  # The place after the turn, from the outcome record.
  defp place(session, %{payload: %{"location" => %{"to" => id}}}) when is_binary(id) do
    name = get_in(session.world_state || %{}, ["locations", id, "name"]) || id
    %{id: id, name: name}
  end

  defp place(_session, _outcome), do: nil

  # The characters whose stored purse is at the turn's place. A character that
  # the admin character page shows (a pack NPC) gets a link there.
  defp present(_session_id, _record, nil), do: []
  defp present(_session_id, nil, _place), do: []

  defp present(session_id, record, place) do
    case purses(record) do
      nil ->
        []

      purses ->
        rows = character_rows(session_id)

        for {slug, purse} <- Enum.sort(purses), purse["location_id"] == place.id do
          row = Map.get(rows, slug, %{})

          %{
            slug: slug,
            name: Map.get(row, :name) || slug,
            coins: purse["coins"],
            controller: Map.get(row, :controller),
            linked: Map.get(row, :pack_npc, false)
          }
        end
    end
  end

  defp character_rows(session_id) do
    GameCharacter
    |> where([c], c.game_session_id == ^session_id)
    |> select(
      [c],
      {c.slug,
       %{
         name: c.name,
         controller: c.controller,
         pack_npc: c.controller == "gm" and fragment("?->>'source' = 'pack'", c.origin)
       }}
    )
    |> Repo.all()
    |> Map.new()
  end
end
