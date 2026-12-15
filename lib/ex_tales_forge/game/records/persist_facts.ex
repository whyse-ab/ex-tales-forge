defmodule TalesForge.Game.Records.Persist.Facts do
  @moduledoc """
  The ledger facts of a turn, written in the turn's transaction (#930).
  They go in after the session lock, in the order the turn booked them.

  Under the lock, the ledger must still end at the `seq` the turn read
  (`:ledger_seq`). When a slash command wrote meanwhile, the turn fails
  with `:ledger_moved` and writes nothing, and the player resends.
  """

  alias TalesForge.Game.Ledger
  alias TalesForge.Game.Schemas.SessionEvent

  @doc "Adds the `seq` check and the inserts of the turn's facts to `multi`."
  @spec multi_insert(Ecto.Multi.t(), map()) :: Ecto.Multi.t()
  def multi_insert(multi, %{session: session, ctx: ctx}) do
    {_ledger, facts} = Map.get(ctx, :ledger, {[], []})

    multi
    |> Ecto.Multi.run(:ledger_seq, fn _repo, _changes -> check(session.id, ctx) end)
    |> insert_facts(session.id, facts)
  end

  defp check(session_id, ctx) do
    if Ledger.last_seq(session_id) == Map.get(ctx, :ledger_seq),
      do: {:ok, :same},
      else: {:error, :ledger_moved}
  end

  defp insert_facts(multi, session_id, facts) do
    facts
    |> Enum.with_index()
    |> Enum.reduce(multi, fn {row, index}, multi ->
      changeset =
        %SessionEvent{player_aware: false}
        |> SessionEvent.changeset(Map.put(row, :game_session_id, session_id))

      Ecto.Multi.insert(multi, {:ledger, index}, changeset)
    end)
  end
end
