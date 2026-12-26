defmodule TalesForge.Game.Chronicle.Append do
  @moduledoc """
  Writes new chronicle rows of one session to Postgres (#1284).
  """

  import Ecto.Query

  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo

  @spec insert(Ecto.UUID.t(), [map()], [map()]) :: [map()]
  def insert(session_id, rows, new) do
    extra = %{
      game_session_id: session_id,
      turn_number: next_turn_number(session_id),
      player_aware: false,
      inserted_at: DateTime.utc_now(:second)
    }

    Repo.insert_all(SessionEvent, Enum.map(new, &Map.merge(&1, extra)))
    rows ++ new
  end

  defp next_turn_number(session_id) do
    Repo.one(
      from t in Turn,
        where: t.game_session_id == ^session_id,
        select: coalesce(max(t.turn_number), 0) + 1
    )
  end
end
