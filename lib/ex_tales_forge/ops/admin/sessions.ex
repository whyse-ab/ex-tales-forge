defmodule TalesForge.Ops.Admin.Sessions do
  @moduledoc """
  The admin session list, and the incomplete games: games with 0 turns that
  nobody changed for more than 24 hours.
  """

  import Ecto.Query

  require Logger

  alias TalesForge.Characters
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo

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
end
