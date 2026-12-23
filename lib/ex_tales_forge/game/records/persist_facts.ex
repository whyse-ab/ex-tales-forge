defmodule TalesForge.Game.Records.Persist.Facts do
  @moduledoc """
  The chronicle facts of a turn, written in the turn's transaction (#930).
  They go in after the session lock, in the order the turn booked them,
  with the turn number.

  Under the lock, the chronicle must still end at the `seq` the turn read
  (`:chronicle_seq`). When a slash command wrote meanwhile, the turn fails
  with `:chronicle_moved` and writes nothing, and the player resends.
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Schemas.SessionEvent

  @doc "Adds the `seq` check and the inserts of the turn's facts to `multi`."
  @spec multi_insert(Ecto.Multi.t(), map()) :: Ecto.Multi.t()
  def multi_insert(multi, %{session: session, ctx: ctx} = store) do
    {_chronicle, facts} = Map.get(ctx, :chronicle, {[], []})

    multi
    |> Ecto.Multi.run(:chronicle_seq, fn _repo, _changes -> check(session.id, ctx) end)
    |> insert_facts(%{game_session_id: session.id, turn_number: store.number}, facts)
  end

  defp check(session_id, ctx) do
    if Chronicle.last_seq(session_id) == Map.get(ctx, :chronicle_seq),
      do: {:ok, :same},
      else: {:error, :chronicle_moved}
  end

  defp insert_facts(multi, ids, facts) do
    facts
    |> Enum.with_index()
    |> Enum.reduce(multi, fn {row, index}, multi ->
      changeset =
        %SessionEvent{player_aware: false}
        |> SessionEvent.changeset(Map.merge(row, ids))

      Ecto.Multi.insert(multi, {:chronicle, index}, changeset)
    end)
  end
end
