defmodule TalesForge.Game.Records do
  @moduledoc """
  The record of a turn: the GM prompt and the characters' purses after the
  turn. Written in the turn's transaction, read by the admin turn view.

  Recording is always on and never changes a turn: a failed write is logged and
  the turn goes on. Writing the same turn again replaces its row, so a retried
  turn leaves one row.
  """

  require Logger

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.TurnRecord
  alias TalesForge.Repo
  alias TalesForge.World.Coins

  @doc """
  Adds a `:turn_record` step for a `%TalesForge.Game.Records.Persist{}` (its session,
  turn number and `ctx.gm_prompt`, the messages the GM got). It reads the purses
  after the earlier steps wrote them. The step never fails the transaction: a
  failed write rolls back to a savepoint and is logged.
  """
  @spec multi_upsert(Ecto.Multi.t(), map()) :: Ecto.Multi.t()
  def multi_upsert(multi, %{session: %{id: session_id}, number: number, ctx: ctx}) do
    Ecto.Multi.run(multi, :turn_record, fn _repo, _changes ->
      {:ok, upsert(session_id, number, Map.get(ctx, :gm_prompt, []))}
    end)
  end

  defp upsert(session_id, number, messages) do
    %TurnRecord{}
    |> TurnRecord.changeset(%{
      game_session_id: session_id,
      turn_number: number,
      gm_prompt: %{"messages" => messages},
      npc_purses: purses(session_id)
    })
    |> Repo.insert(
      mode: :savepoint,
      on_conflict: {:replace, [:gm_prompt, :npc_purses]},
      conflict_target: [:game_session_id, :turn_number]
    )
    |> case do
      {:ok, row} -> row
      {:error, changeset} -> not_stored(session_id, number, inspect(changeset.errors))
    end
  rescue
    e -> not_stored(session_id, number, Exception.message(e))
  end

  defp not_stored(session_id, number, why) do
    Logger.warning("turn record not stored session=#{session_id} turn=#{number} #{why}")
    nil
  end

  @doc "The record of one turn, or nil."
  @spec get(Ecto.UUID.t(), pos_integer()) :: TurnRecord.t() | nil
  def get(session_id, turn_number),
    do: Repo.get_by(TurnRecord, game_session_id: session_id, turn_number: turn_number)

  @doc """
  The outcome records (`turn.outcome` event payloads) of a session, in one
  query: `%{turn_number => record}`.
  """
  @spec outcomes(Ecto.UUID.t()) :: %{integer() => map()}
  def outcomes(session_id) do
    SessionEvent
    |> where([e], e.game_session_id == ^session_id and e.kind == "turn.outcome")
    |> select([e], {e.turn_number, e.payload})
    |> Repo.all()
    |> Map.new()
  end

  # Each character's place and coins: `%{slug => %{"location_id" => _, "coins" => _}}`.
  # The coins are the purse on the chronicle (#920).
  defp purses(session_id) do
    rows = Chronicle.load(session_id)

    GameCharacter
    |> where([c], c.game_session_id == ^session_id)
    |> select([c], {c.id, c.slug, c.location_id})
    |> Repo.all()
    |> Map.new(fn {id, slug, location_id} ->
      {slug,
       %{"location_id" => location_id, "coins" => Coins.add_coins(%{}, Chronicle.purse(rows, id))}}
    end)
  end
end
