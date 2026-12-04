defmodule TalesForge.CharacterCreation.Begin.Session do
  @moduledoc """
  The session of `TalesForge.CharacterCreation.Begin`, made in one transaction
  with taking the draft's row: if the row changed since the page saw it,
  nothing is made and the answer is `{:error, :stale}`; if the session cannot
  be made, the row stays.

  The row is taken with `TalesForge.CharacterDrafts.claim/2`.
  """
  alias TalesForge.CharacterDrafts
  alias TalesForge.GameSessions
  alias TalesForge.Repo

  @doc "Takes the row `{owner, id, seen}` and creates the session from `attrs` (`GameSessions.create_session/1`)."
  @spec create({String.t() | nil, Ecto.UUID.t() | nil, DateTime.t() | nil}, map()) ::
          {:ok, struct()} | {:error, term()}
  def create({owner, id, seen}, attrs) do
    Repo.transaction(fn ->
      with :ok <- CharacterDrafts.claim({owner, id}, seen),
           {:ok, session} <- GameSessions.create_session(attrs) do
        session
      else
        :stale -> Repo.rollback(:stale)
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end
end
