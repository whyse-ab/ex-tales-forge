defmodule TalesForge.Game.Ledger.Hooks.Book do
  @moduledoc """
  Books new ledger rows of `session_id` and returns the ledger with them,
  as `Ledger` does for its own requests (#899).
  """

  alias TalesForge.Game.Ledger
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Repo

  @doc "Inserts `new` rows and returns `rows` with them."
  @spec append(Ecto.UUID.t(), [Ledger.row()], [Ledger.row()]) :: [Ledger.row()]
  def append(session_id, rows, new) do
    Enum.each(new, fn row ->
      %SessionEvent{player_aware: false}
      |> SessionEvent.changeset(Map.put(row, :game_session_id, session_id))
      |> Repo.insert!()
    end)

    rows ++ new
  end
end
