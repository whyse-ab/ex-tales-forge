defmodule TalesForge.TurnView do
  @moduledoc """
  Everything the admin one-turn view shows for one turn (read only).

  A turn written since the turn record (`TalesForge.TurnRecords`) has its
  events keyed by turn number. An older turn has no turn number on its events
  and no record: its events are the ones at the turn's world tick, and the
  view says so (`by_tick`). Zero-tick turns share a tick, so such a match can
  mix turns.

  Memories are counted per character in two kinds. A memory of an event with a
  turn number is exact. A memory with no such event, written by the GM or from
  an old event, can only be placed by its tick, so it is counted apart and
  marked "by tick".
  """

  import Ecto.Query

  alias TalesForge.Repo
  alias TalesForge.Schemas.{AICall, CharacterMemory, GameCharacter, SessionEvent, Turn}
  alias TalesForge.TurnRecords

  @typedoc "The memory counts of one character at one turn."
  @type counts :: %{
          this: non_neg_integer(),
          this_by_tick: non_neg_integer(),
          total: non_neg_integer(),
          total_by_tick: non_neg_integer()
        }

  @typedoc "One character of the session, as it stood after the turn."
  @type character :: %{
          slug: String.t(),
          name: String.t() | nil,
          pack?: boolean(),
          location_id: String.t() | nil,
          coins: map(),
          memories: counts()
        }

  @typedoc "The view of one turn."
  @type t :: %{
          turn: Turn.t(),
          record: TalesForge.Schemas.TurnRecord.t() | nil,
          tick: integer() | nil,
          by_tick: boolean(),
          jev: map() | nil,
          events: [SessionEvent.t()],
          prev: pos_integer() | nil,
          next: pos_integer() | nil,
          characters: [character()]
        }

  @doc "The view of turn `number` of the session, or `:error` when there is no such turn."
  @spec get(Ecto.UUID.t(), pos_integer()) :: {:ok, t()} | :error
  def get(session_id, number) do
    case Repo.get_by(Turn, game_session_id: session_id, turn_number: number) do
      nil -> :error
      turn -> {:ok, build(turn)}
    end
  end

  defp build(%Turn{game_session_id: session_id, turn_number: number} = turn) do
    tick = tick(session_id, number)
    {events, by_tick} = events(session_id, {number, tick})

    %{
      turn: turn,
      record: TurnRecords.get(session_id, number),
      tick: tick,
      by_tick: by_tick,
      jev: jev(session_id, number),
      events: events,
      prev: neighbour(session_id, number, :prev),
      next: neighbour(session_id, number, :next),
      characters: characters(session_id, {number, tick})
    }
  end

  # The world tick of the turn: its `gm_reasoning` event always holds the turn number.
  defp tick(session_id, number) do
    SessionEvent
    |> where([e], e.game_session_id == ^session_id and e.kind == "gm_reasoning")
    |> where([e], fragment("(?->>'turn_number')::int", e.payload) == ^number)
    |> select([e], e.tick)
    |> limit(1)
    |> Repo.one()
  end

  defp events(session_id, {number, tick}) do
    exact = event_query(session_id) |> where([e], e.turn_number == ^number) |> Repo.all()

    if exact == [] and tick,
      do:
        {event_query(session_id)
         |> where([e], is_nil(e.turn_number) and e.tick == ^tick)
         |> Repo.all(), true},
      else: {exact, false}
  end

  defp event_query(session_id) do
    SessionEvent
    |> where([e], e.game_session_id == ^session_id)
    |> order_by([e], asc: e.inserted_at, asc: e.id)
  end

  defp jev(session_id, number) do
    AICall
    |> where([c], c.game_session_id == ^session_id and c.purpose == "turn.intent")
    |> where([c], c.turn_number == ^number)
    |> order_by([c], desc: c.inserted_at, desc: c.started_at)
    |> select([c], c.meta)
    |> limit(1)
    |> Repo.one()
  end

  defp neighbour(session_id, number, :prev) do
    Turn
    |> where([t], t.game_session_id == ^session_id and t.turn_number < ^number)
    |> select([t], max(t.turn_number))
    |> Repo.one()
  end

  defp neighbour(session_id, number, :next) do
    Turn
    |> where([t], t.game_session_id == ^session_id and t.turn_number > ^number)
    |> select([t], min(t.turn_number))
    |> Repo.one()
  end

  defp characters(session_id, at) do
    rows =
      GameCharacter
      |> where([c], c.game_session_id == ^session_id)
      |> order_by([c], asc: c.controller, asc: c.slug)
      |> Repo.all()

    counts = memory_counts(Enum.map(rows, & &1.id), at)
    purses = purses(session_id, at)

    Enum.map(rows, fn c ->
      purse = Map.get(purses, c.slug, %{"location_id" => c.location_id, "coins" => c.coins})

      %{
        slug: c.slug,
        name: c.name,
        pack?: c.controller == "gm" and c.origin["source"] == "pack",
        location_id: purse["location_id"],
        coins: purse["coins"] || %{},
        memories: Map.get(counts, c.id, %{this: 0, this_by_tick: 0, total: 0, total_by_tick: 0})
      }
    end)
  end

  # The purses after the turn, from its record; empty for an old turn (the rows then show now).
  defp purses(session_id, {number, _tick}) do
    case TurnRecords.get(session_id, number) do
      nil -> %{}
      record -> record.npc_purses
    end
  end

  defp memory_counts([], _at), do: %{}

  defp memory_counts(ids, {number, tick}) do
    tick = tick || -1

    CharacterMemory
    |> join(:left, [m], e in SessionEvent, on: e.id == m.session_event_id)
    |> where([m], m.character_id in ^ids)
    |> group_by([m], m.character_id)
    |> select(
      [m, e],
      {m.character_id, filter(count(m.id), e.turn_number == ^number),
       filter(count(m.id), is_nil(e.turn_number) and coalesce(e.tick, m.tick) == ^tick),
       filter(count(m.id), e.turn_number <= ^number),
       filter(count(m.id), is_nil(e.turn_number) and coalesce(e.tick, m.tick) <= ^tick)}
    )
    |> Repo.all()
    |> Map.new(fn {id, this, this_by_tick, total, total_by_tick} ->
      {id, %{this: this, this_by_tick: this_by_tick, total: total, total_by_tick: total_by_tick}}
    end)
  end

  @doc "The GM messages as one plain text, for the \"copy full prompt\" control."
  @spec prompt_text([map()]) :: String.t()
  def prompt_text(messages) do
    Enum.map_join(messages, "\n\n", fn m -> "[#{m["role"]}]\n#{content(m["content"])}" end)
  end

  @doc "The text of a message's content (a string, or JSON for any other shape)."
  @spec content(term()) :: String.t()
  def content(text) when is_binary(text), do: text
  def content(other), do: Jason.encode!(other, pretty: true)
end
