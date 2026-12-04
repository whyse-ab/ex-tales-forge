defmodule TalesForge.CharacterDrafts.Guarded do
  @moduledoc """
  Saving a draft row only over the version the writer last saw: a
  compare-and-set on the row's `updated_at` (microseconds), with no
  migration. The creation page (`TalesForgeWeb.CreationLive.Keep`) keeps the
  stamp it last read or wrote; a writer that is behind (a GM answer from a
  socket that a reconnect replaced, a second tab) gets `:stale` and the
  fresh row instead of writing over it.

  Like `TalesForge.CharacterDrafts.Store`, every query takes the owner, so a
  player never reaches another player's row.
  """

  import Ecto.Query, only: [from: 2]

  alias TalesForge.CharacterCreation.Draft
  alias TalesForge.CharacterDrafts.{StoredDraft, Term}
  alias TalesForge.Repo

  @typedoc "The `updated_at` of a row, as the writer last saw it."
  @type stamp :: DateTime.t()

  @doc """
  The draft in the row `id` of `owner` for `adventure_id`, with its stamp, or
  `:error` (bad id, missing row, another player's, another adventure).
  """
  @spec fetch(String.t(), String.t(), String.t()) :: {:ok, Draft.t(), stamp()} | :error
  def fetch(owner, id, adventure_id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %StoredDraft{draft: bin, updated_at: at} <- Repo.one(owned(owner, id)),
         {:ok, draft} <- Term.open(bin, adventure_id) do
      {:ok, draft, at}
    else
      _ -> :error
    end
  end

  @doc """
  Saves `draft` in the row `{owner, id}`:

  * no owner: nothing is stored;
  * no `id`: a new row;
  * the row `id` still has the stamp `seen`: it is replaced;
  * the row has a newer stamp: `{:stale, fresh_draft, fresh_stamp}`, nothing written;
  * the row is gone (the tale began in another tab): a new row, with a new id.
  """
  @spec put({String.t() | nil, Ecto.UUID.t() | nil}, Draft.t(), stamp() | nil) ::
          {:ok, Ecto.UUID.t() | nil, stamp() | nil} | {:stale, Draft.t(), stamp()}
  def put({nil, id}, _draft, _seen), do: {:ok, id, nil}
  def put({owner, nil}, draft, _seen), do: create(owner, draft)

  def put({owner, id}, %Draft{} = draft, seen) do
    now = DateTime.utc_now()
    query = from(d in owned(owner, id), where: d.updated_at == ^seen)

    case Repo.update_all(query, set: [draft: Term.encode(draft), updated_at: now]) do
      {1, _} -> {:ok, id, now}
      {0, _} -> missed(owner, id, draft)
    end
  end

  defp missed(owner, id, draft) do
    case fetch(owner, id, draft.adventure_id) do
      {:ok, fresh, at} -> {:stale, fresh, at}
      :error -> create(owner, draft)
    end
  end

  defp create(owner, draft) do
    now = DateTime.utc_now()

    row =
      Repo.insert!(%StoredDraft{
        owner: owner,
        adventure_id: draft.adventure_id,
        draft: Term.encode(draft),
        inserted_at: now,
        updated_at: now
      })

    {:ok, row.id, now}
  end

  defp owned(owner, id), do: from(d in StoredDraft, where: d.owner == ^owner and d.id == ^id)
end
