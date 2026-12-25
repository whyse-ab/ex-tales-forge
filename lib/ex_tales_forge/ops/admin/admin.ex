defmodule TalesForge.Ops.Admin do
  @moduledoc """
  Owns: Admin reads of sessions, their NPCs and turns, the turn view and the turn diff.

  Does not belong here: Admin sign-in (use Accounts). Turn rules and turn records (use Game). Playtest runs (use Ops.Playtest).

  Admin context for sessions, their NPCs, turns, and NPC definition files.

  This is the public module of the Admin sub-area of Ops (decision 0012).
  Other areas call this module, not the Admin internals. The turn view and
  turn diff functions at the end delegate at run time to
  `TalesForge.Ops.Admin.TurnView`, `TalesForge.Ops.Admin.TurnDiff` and
  `TalesForge.Ops.Admin.TurnDiff.Hunks`.

  Types: the data that callers get back or pattern-match on.

    * `t:TalesForge.Ops.Admin.TurnView.t/0`: one stored turn, as the admin
      turn page shows it (`turn_view/2`).
    * `t:TalesForge.Ops.Admin.TurnDiff.t/0`: the line diff of one section
      (`turn_diff/2`).
  """

  import Ecto.Query

  require Logger

  alias TalesForge.Characters
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Ops.Admin.{TurnDiff, TurnView}
  alias TalesForge.Ops.Admin.TurnDiff.Hunks
  alias TalesForge.Repo
  alias TalesForge.World.Schemas.Scene

  @doc "Row counts for the admin dashboard."
  @spec stats() :: %{atom() => non_neg_integer()}
  def stats do
    %{
      sessions: Repo.aggregate(GameSession, :count, :id),
      active_sessions:
        GameSession
        |> where([s], s.status == "active")
        |> Repo.aggregate(:count, :id),
      turns: Repo.aggregate(Turn, :count, :id),
      npcs:
        Characters.Schemas.GameCharacter
        |> where([c], c.controller == "gm" and fragment("?->>'source' = 'pack'", c.origin))
        |> Repo.aggregate(:count, :id),
      scenes: Repo.aggregate(Scene, :count, :id)
    }
  end

  @doc "Every session, newest first, with its turn count, location and character name."
  @spec list_sessions(keyword()) :: [map()]
  def list_sessions(opts \\ []) do
    cutoff = incomplete_cutoff(opts)

    sessions =
      GameSession
      |> where(
        [s],
        s.updated_at < ^cutoff or
          exists(from(t in Turn, where: t.game_session_id == parent_as(:session).id))
      )
      |> from(as: :session)
      |> order_by([s], desc: s.inserted_at)
      |> Repo.all()
      |> Characters.put_sheets()

    counts = turn_counts(Enum.map(sessions, & &1.id))

    Enum.map(sessions, fn session ->
      %{
        session: session,
        turn_count: Map.get(counts, session.id, 0),
        location_name: session_location(session),
        character_name: session_character_name(session)
      }
    end)
  end

  @spec count_incomplete_games(keyword()) :: non_neg_integer()
  def count_incomplete_games(opts \\ []) do
    opts |> incomplete_cutoff() |> incomplete_games() |> Repo.aggregate(:count, :id)
  end

  @spec delete_incomplete_games(keyword()) :: non_neg_integer()
  def delete_incomplete_games(opts \\ []) do
    {count, _} = opts |> incomplete_cutoff() |> incomplete_games() |> Repo.delete_all()
    Logger.info("admin deleted incomplete games older than 24 hours count=#{count}")
    count
  end

  defp incomplete_cutoff(opts) do
    opts
    |> Keyword.get_lazy(:now, &DateTime.utc_now/0)
    |> DateTime.add(-24, :hour)
    |> DateTime.truncate(:second)
  end

  defp incomplete_games(cutoff) do
    from(s in GameSession,
      as: :session,
      where:
        s.updated_at < ^cutoff and
          not exists(from(t in Turn, where: t.game_session_id == parent_as(:session).id))
    )
  end

  @doc """
  The session `id` with its character sheet and the `:preload` option's
  associations; raises when there is none.
  """
  @spec get_session!(Ecto.UUID.t(), keyword()) :: GameSession.t()
  def get_session!(id, opts \\ []) do
    preloads = Keyword.get(opts, :preload, [])

    GameSession
    |> Repo.get!(id)
    |> Characters.put_sheets()
    |> TalesForge.Game.put_goods()
    |> Repo.preload(preloads)
  end

  @doc "A changeset for the admin session form (name, status, world state, clock)."
  @spec change_session(GameSession.t(), map()) :: Ecto.Changeset.t()
  def change_session(%GameSession{} = session, attrs \\ %{}) do
    TalesForge.Game.session_changeset(session, attrs)
  end

  @doc "Saves the admin session form's `attrs` onto the session."
  @spec update_session(GameSession.t(), map()) ::
          {:ok, GameSession.t()} | {:error, Ecto.Changeset.t()}
  def update_session(%GameSession{} = session, attrs) do
    session
    |> TalesForge.Game.session_changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Saves an edited world state. Its `"character"` is the player character's
  sheet, so the session and the characters rows are written in one
  transaction (`TalesForge.Characters.save_session/1`). The row is the only
  copy of the sheet, so an edit without `"character"` keeps the current one.
  """
  @spec update_session_world_state(%{id: Ecto.UUID.t()}, String.t()) ::
          {:ok, GameSession.t()} | {:error, term()}
  def update_session_world_state(session, json_string)
      when is_binary(json_string) do
    with {:ok, world_state} <- decode_json_map(json_string) do
      current = get_session!(Map.get(session, :id))

      current
      |> TalesForge.Game.session_changeset(%{
        world_state: keep_character(world_state, current.world_state)
      })
      |> Characters.save_session()
    end
  end

  defp keep_character(edited, %{"character" => %{} = sheet}),
    do: Map.put_new(edited, "character", sheet)

  defp keep_character(edited, _current), do: edited

  @doc """
  Deletes the session. The foreign keys cascade: turns, scenes, characters,
  session events, front instances and playtest runs go with it; AI call rows
  keep their data with `game_session_id` set to NULL.
  """
  @spec delete_session(map()) :: :ok
  def delete_session(session) do
    id = Map.get(session, :id)
    name = Map.get(session, :name, "unknown")
    Logger.info("admin deleting session id=#{id} name=#{name}")

    case Repo.get(GameSession, id) do
      nil -> :ok
      found -> Repo.delete!(found)
    end

    :ok
  end

  @doc """
  Deletes the session's pack NPCs (their character rows and memories) and
  seeds them again from the pack files. Each NPC's relationship to the
  player character is keyed again by the next turn.
  """
  @spec reset_session_npcs(map()) :: {:ok, GameSession.t()} | {:error, Ecto.Changeset.t()}
  def reset_session_npcs(session) do
    id = Map.get(session, :id)
    slugs = id |> Characters.list() |> Enum.map(& &1.npc_id)

    from(c in Characters.Schemas.GameCharacter,
      where: c.game_session_id == ^id and c.slug in ^slugs
    )
    |> Repo.delete_all()

    # For seed/refresh we need the Ecto struct or world_state; fetch fresh
    ecto_session = get_session!(id)
    Characters.seed_session(ecto_session, npcs_only: true)
  end

  @doc """
  Saves `json_string` (a JSON object) as the NPC's runtime state: its place,
  mood and stock go to their columns, the rest to `runtime`
  (`TalesForge.Characters.change/2`). The relationship score is
  a fact, not part of the row: an edit of it is not saved. `npc` is the copy the admin page
  edited: when its row changed after that copy was read (a turn played, a
  trade), nothing is saved and the result is `{:error, :stale}`.
  """
  @spec update_npc_runtime_state(Characters.person(), String.t()) ::
          {:ok, Characters.person()} | {:error, :stale | String.t()}
  def update_npc_runtime_state(npc, json_string) when is_binary(json_string) do
    with {:ok, runtime_state} <- decode_json_map(json_string) do
      npc
      |> Characters.change(runtime_state)
      |> Repo.update(stale_error_field: :lock_version)
      |> saved_npc()
    end
  end

  defp saved_npc({:ok, row}), do: {:ok, Characters.person(row)}

  defp saved_npc({:error, %Ecto.Changeset{errors: errors}}) do
    if Keyword.has_key?(errors, :lock_version),
      do: {:error, :stale},
      else: {:error, "Invalid runtime state: #{inspect(errors)}"}
  end

  @doc "The session's turns, newest first."
  @spec list_turns(Ecto.UUID.t()) :: [Turn.t()]
  def list_turns(session_id) do
    Turn
    |> where([t], t.game_session_id == ^session_id)
    |> order_by([t], desc: t.turn_number)
    |> Repo.all()
  end

  @doc "`data` as pretty JSON, for the admin JSON editors."
  @spec encode_json(term()) :: String.t()
  def encode_json(data) do
    Jason.encode!(data, pretty: true)
  end

  @doc "The JSON object in `json_string`, or a plain error for the admin page."
  @spec decode_json_map(String.t()) :: {:ok, map()} | {:error, String.t()}
  def decode_json_map(json_string) when is_binary(json_string) do
    case Jason.decode(json_string) do
      {:ok, map} when is_map(map) -> {:ok, map}
      {:ok, _} -> {:error, "JSON must be an object"}
      {:error, %Jason.DecodeError{position: at}} -> {:error, "Invalid JSON at position #{at + 1}"}
    end
  end

  defp turn_counts([]), do: %{}

  defp turn_counts(session_ids) do
    Turn
    |> where([t], t.game_session_id in ^session_ids)
    |> group_by([t], t.game_session_id)
    |> select([t], {t.game_session_id, count(t.id)})
    |> Repo.all()
    |> Map.new()
  end

  defp session_location(session) do
    world_state = session.world_state || %{}
    Map.get(world_state, "location_name", Map.get(world_state, "location_id", "—"))
  end

  defp session_character_name(session) do
    world_state = session.world_state || %{}
    get_in(world_state, ["character", "name"]) || "—"
  end

  # Turn view and turn diff

  @doc "One stored turn of a session, or nil (`TalesForge.Ops.Admin.TurnView.load/2`)."
  @spec turn_view(GameSession.t(), pos_integer()) :: TurnView.t() | nil
  defdelegate turn_view(session, number), to: TurnView, as: :load

  @doc "The number of the last turn of a session (`TalesForge.Ops.Admin.TurnView.last_number/1`)."
  @spec last_turn_number(GameSession.t()) :: non_neg_integer()
  defdelegate last_turn_number(session), to: TurnView, as: :last_number

  @doc "The line diff of two section texts (`TalesForge.Ops.Admin.TurnDiff.compare/2`)."
  @spec turn_diff(String.t() | nil | :no_turn, String.t() | nil) :: TurnDiff.t()
  defdelegate turn_diff(previous, current), to: TurnDiff, as: :compare

  @doc "The hunks of diff lines, or `:unchanged` (`TalesForge.Ops.Admin.TurnDiff.Hunks.build/1`)."
  @spec diff_hunks([TurnDiff.line()]) :: [Hunks.chunk()] | :unchanged
  defdelegate diff_hunks(lines), to: Hunks, as: :build
end

defmodule TalesForge.Ops.Admin.TurnView do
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
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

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
          record: TalesForge.Game.Schemas.TurnRecord.t() | nil,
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
  @spec load(TalesForge.Game.Schemas.GameSession.t(), pos_integer()) :: t() | nil
  def load(session, number) do
    case Repo.get_by(Turn, game_session_id: session.id, turn_number: number) do
      nil -> nil
      turn -> build(session, turn)
    end
  end

  @doc "The highest turn number of `session`, or 0 when it has no turn."
  @spec last_number(TalesForge.Game.Schemas.GameSession.t()) :: non_neg_integer()
  def last_number(session) do
    Turn
    |> where([t], t.game_session_id == ^session.id)
    |> select([t], max(t.turn_number))
    |> Repo.one()
    |> Kernel.||(0)
  end

  defp build(session, turn) do
    events = tied_events(session.id, turn.turn_number)
    record = TalesForge.Game.turn_record(session.id, turn.turn_number)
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
