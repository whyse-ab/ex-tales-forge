defmodule TalesForge.Game.Turn.State.Facts do
  @moduledoc """
  The ledger facts on the turn conn (#930). The turn loads the session's
  ledger rows one time, when it starts. The steps book requests
  on the conn and write no ledger row. The persist step writes
  the booked facts once, with the turn row.
  """

  alias TalesForge.Game.Ledger

  @doc "Loads the session's ledger rows and the `seq` of its last row."
  @spec load(map()) :: map()
  def load(%{session: session} = turn),
    do: %{turn | ledger: Ledger.load(session.id), ledger_seq: Ledger.last_seq(session.id)}

  @doc "The ledger as the turn sees it now: the rows it loaded, then its own facts."
  @spec rows(map()) :: [Ledger.row()]
  def rows(%{ledger: ledger, facts: facts}), do: ledger ++ facts

  @doc """
  Books one ledger `request` on the conn, with no database write. Runs
  `TalesForge.Game.Ledger.decide/2` on the rows the turn sees (`rows/1`),
  adds the new rows to `facts` and returns `{reply, turn}`.
  """
  @spec book(map(), term()) :: {term(), map()}
  def book(%{facts: facts} = turn, request) do
    {reply, new} = Ledger.decide(rows(turn), request)
    {reply, %{turn | facts: facts ++ new}}
  end
end
