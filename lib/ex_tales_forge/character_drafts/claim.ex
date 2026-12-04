defmodule TalesForge.CharacterDrafts.Claim do
  @moduledoc """
  Taking a draft row away for the tale that begins from it, only while the row
  still has the stamp the writer last saw (`TalesForge.CharacterDrafts.Guarded`):
  a compare-and-set delete on `updated_at`, with no migration.

  Call it inside the transaction that makes the session
  (`TalesForge.CharacterCreation.Begin.Session`), so a stale row leaves no
  session behind.
  """

  import Ecto.Query, only: [from: 2]

  alias TalesForge.CharacterDrafts.{Guarded, StoredDraft}
  alias TalesForge.Repo

  @doc """
  * `:ok`: the row had the stamp and is deleted, or there is no row to take
    (no owner, no id, or it is gone);
  * `:stale`: the row is newer, so the tale must not begin from this draft.
  """
  @spec take({String.t() | nil, Ecto.UUID.t() | nil}, Guarded.stamp() | nil) :: :ok | :stale
  def take({nil, _id}, _seen), do: :ok
  def take({_owner, nil}, _seen), do: :ok

  def take({owner, id}, seen) do
    row = from(d in StoredDraft, where: d.owner == ^owner and d.id == ^id)

    case Repo.delete_all(from(d in row, where: d.updated_at == ^seen)) do
      {1, _} -> :ok
      {0, _} -> if Repo.exists?(row), do: :stale, else: :ok
    end
  end
end
