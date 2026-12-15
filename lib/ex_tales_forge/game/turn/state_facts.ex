defmodule TalesForge.Game.Turn.State.Facts do
  @moduledoc """
  The chronicle facts on the turn conn (#930). The turn loads the session's
  chronicle rows one time, when it starts. The steps book requests
  on the conn and write no chronicle row. The persist step writes
  the booked facts once, with the turn row.
  """

  alias TalesForge.Game.Chronicle

  @doc "Loads the session's chronicle rows and the `seq` of its last row."
  @spec load(map()) :: map()
  def load(%{session: session} = turn),
    do: %{
      turn
      | chronicle: Chronicle.load(session.id),
        chronicle_seq: Chronicle.last_seq(session.id)
    }

  @doc "The chronicle as the turn sees it now: the rows it loaded, then its own facts."
  @spec rows(map()) :: [Chronicle.row()]
  def rows(%{chronicle: chronicle, facts: facts}), do: chronicle ++ facts

  @doc """
  Books one chronicle `request` on the conn, with no database write. Runs
  `TalesForge.Game.Chronicle.decide/2` on the rows the turn sees (`rows/1`),
  adds the new rows to `facts` and returns `{reply, turn}`.
  """
  @spec book(map(), term()) :: {term(), map()}
  def book(%{facts: facts} = turn, request) do
    {reply, new} = Chronicle.decide(rows(turn), request)
    {reply, %{turn | facts: facts ++ new}}
  end
end
