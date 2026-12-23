defmodule TalesForge.Game.Chronicle.Story do
  @moduledoc """
  The stored story entries of chronicle-only commands (#1043, decision 0072).

  Chronicle-only commands (such as `/look`, `/skills`, an `ok` purchase, a
  clarifying question or a refusal) never create a `turns` row. This module
  appends each shown entry as a `chronicle.entry` row in `session_events`
  when `TalesForge.Game.Chronicle.Talk.player/3` resolves it, and merges them
  into the transcript for `TalesForge.Game.Sessions.transcript/1` on reload.
  """

  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Processor.Scene
  alias TalesForge.Game.Prose
  alias TalesForge.Game.Schemas.{GameSession, SessionEvent, Turn}
  alias TalesForge.Repo

  @kind "chronicle.entry"

  @typedoc "Sort key for merging scenes, turns and chronicle entries in transcript order."
  @type sort_key :: {DateTime.t(), non_neg_integer(), integer(), integer()}

  @doc "The `session_events` kind for a shown chronicle-only story entry."
  @spec kind() :: String.t()
  def kind, do: @kind

  @doc """
  Appends one `chronicle.entry` row in `session_events` when `said` shows in
  the story as a chronicle-only reply, and returns `said`. Speech, `/ask` and
  `/say` play a turn instead, so they are skipped.
  """
  @spec record(map(), {Ecto.UUID.t(), String.t(), [Chronicle.row()]}, String.t()) :: map()
  def record(%{command: nil} = said, _at, _text), do: said

  def record(%{outcome: {kind, _}} = said, _at, _text) when kind in [:ask, :said], do: said

  def record(
        %{command: %Command{}, outcome: {kind, _}} = said,
        {session_id, actor, rows},
        text
      ) do
    %SessionEvent{player_aware: false}
    |> SessionEvent.changeset(%{
      game_session_id: session_id,
      kind: @kind,
      actor: actor,
      tick: current_tick(said[:facts], rows),
      turn_number: last_turn_number(session_id),
      payload: %{
        "player_text" => String.trim(text),
        "engine_line" => engine_line(said),
        "prose" => blank_to_nil(said[:prose]),
        "outcome" => Atom.to_string(kind)
      }
    })
    |> Repo.insert!()

    said
  end

  def record(said, _at, _text), do: said

  @doc """
  The engine line that the play page shows for `said`, or nil when `PlayLive.Said`
  hides it (clarifying questions, refusals, and `/look` with narration).
  """
  @spec engine_line(map()) :: String.t() | nil
  def engine_line(%{outcome: {kind, _}}) when kind in [:clarify, :refused], do: nil

  def engine_line(%{command: %{verb: :look}, prose: prose})
      when is_binary(prose) and prose != "",
      do: nil

  def engine_line(%{outcome: {_status, reply}}), do: blank_to_nil(reply)
  def engine_line(_said), do: nil

  @doc """
  Builds the full story transcript for `session`, merging scenes, turns and
  stored chronicle-only entries by `inserted_at`.
  """
  @spec transcript(GameSession.t(), (Turn.t() -> map())) :: [map()]
  def transcript(%GameSession{} = session, gm_entry_fn) do
    scene_rows =
      Enum.map(session.scenes, fn scene ->
        {{scene.inserted_at, 0, 0, 0}, Scene.build_entry(scene)}
      end)

    turn_rows =
      session.turns
      |> Enum.sort_by(& &1.turn_number)
      |> Enum.flat_map(&turn_entries(&1, gm_entry_fn))

    (scene_rows ++ turn_rows ++ transcript_rows(session.id))
    |> Enum.sort_by(fn {key, _entry} -> key end, &compare_keys/2)
    |> Enum.map(fn {_key, entry} -> entry end)
  end

  @doc """
  The stored chronicle story entries for `session_id` as `{sort_key, entry}`
  pairs, ordered by `seq`.
  """
  @spec transcript_rows(Ecto.UUID.t()) :: [{sort_key(), map()}]
  def transcript_rows(session_id) do
    from(e in SessionEvent,
      where: e.game_session_id == ^session_id and e.kind == @kind,
      order_by: fragment("seq"),
      select: {e.id, e.inserted_at, e.turn_number, fragment("seq"), e.payload}
    )
    |> Repo.all()
    |> Enum.flat_map(&to_rows/1)
  end

  defp turn_entries(turn, gm_entry_fn) do
    key = {turn.inserted_at, 1, turn.turn_number, 0}

    [
      {key, %{id: "#{turn.id}-player", role: "player", text: turn.player_action}},
      {key, gm_entry_fn.(turn)}
    ] ++ thought_rows(turn, key)
  end

  # Board card 845b6b15: a stored thought follows its GM entry (flag on only).
  defp thought_rows(%{thought: %{"text" => text} = thought} = turn, key) when is_binary(text),
    do: [{key, Characters.thought_entry(turn.id, thought)}]

  defp thought_rows(_turn, _key), do: []

  defp compare_keys({at_a, rank_a, turn_a, seq_a}, {at_b, rank_b, turn_b, seq_b}) do
    case DateTime.compare(at_a, at_b) do
      :lt -> true
      :gt -> false
      :eq -> {rank_a, turn_a, seq_a} <= {rank_b, turn_b, seq_b}
    end
  end

  defp to_rows({id, inserted_at, turn_number, seq, payload}) do
    key = {inserted_at, 1, turn_number || 0, seq}
    prefix = "chronicle-#{id}"

    entries =
      [%{id: "#{prefix}-player", role: "player", text: payload["player_text"] || ""}] ++
        optional_entry("#{prefix}-engine", "engine", payload["engine_line"]) ++
        optional_entry("#{prefix}-gm", "gm", Prose.plain(payload["prose"]))

    Enum.map(entries, &{key, &1})
  end

  defp optional_entry(id, role, text) when is_binary(text) and text != "",
    do: [%{id: id, role: role, text: text}]

  defp optional_entry(_id, _role, _text), do: []

  defp blank_to_nil(text) when is_binary(text) and text != "", do: text
  defp blank_to_nil(_text), do: nil

  defp current_tick([_ | _] = facts, _rows), do: List.last(facts).tick
  defp current_tick(_facts, rows), do: Chronicle.tick(rows)

  defp last_turn_number(session_id) do
    Repo.one(
      from t in Turn,
        where: t.game_session_id == ^session_id,
        select: coalesce(max(t.turn_number), 0)
    )
  end
end
