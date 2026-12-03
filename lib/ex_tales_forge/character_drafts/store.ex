defmodule TalesForge.CharacterDrafts.Store do
  @moduledoc """
  The queries behind `TalesForge.CharacterDrafts`, which has the documented
  API. A draft is one row (`character_drafts`) with its own id; every read or
  write takes the owner as well as the id, so a player never reaches another
  player's draft.
  """

  import Ecto.Query, only: [from: 2]

  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterCreation.Draft
  alias TalesForge.CharacterDrafts.StoredDraft
  alias TalesForge.Repo

  # How many recent rows `latest/2` reads to find one that is still open.
  @recent 20

  @doc "Stores `draft` as a new row for `owner` and returns its id."
  @spec create(String.t(), Draft.t()) :: {:ok, Ecto.UUID.t()}
  def create(owner, %Draft{} = draft) when is_binary(owner) do
    now = DateTime.utc_now()

    row =
      Repo.insert!(%StoredDraft{
        owner: owner,
        adventure_id: draft.adventure_id,
        draft: :erlang.term_to_binary(draft),
        inserted_at: now,
        updated_at: now
      })

    {:ok, row.id}
  end

  @doc """
  The row `id` of `owner` when `id` is set and the row exists, else a new row.
  Returns the id the draft now has (`nil` for no owner). When the row is gone (the
  tale began in another tab, or the draft was deleted) the draft goes into a new
  row, so the id returned differs from `id`.
  """
  @spec save(String.t() | nil, Ecto.UUID.t() | nil, Draft.t()) :: {:ok, Ecto.UUID.t() | nil}
  def save(nil, id, _draft), do: {:ok, id}
  def save(owner, nil, draft), do: create(owner, draft)

  def save(owner, id, draft) do
    case update(owner, id, draft) do
      :ok -> {:ok, id}
      :error -> create(owner, draft)
    end
  end

  @doc "Replaces the draft in the row `id` of `owner`. `:error` when `owner` has no such row."
  @spec update(String.t(), Ecto.UUID.t(), Draft.t()) :: :ok | :error
  def update(owner, id, %Draft{} = draft) when is_binary(owner) and is_binary(id) do
    set = [draft: :erlang.term_to_binary(draft), updated_at: DateTime.utc_now()]

    case Repo.update_all(owned(owner, id), set: set) do
      {1, _} -> :ok
      {0, _} -> :error
    end
  end

  @doc """
  The draft in the row `id` of `owner`, for `adventure_id`. `:error` when the
  id is not a UUID, the row is missing or another player's, or it holds another
  adventure.
  """
  @spec fetch(String.t(), String.t(), String.t()) :: {:ok, Draft.t()} | :error
  def fetch(owner, id, adventure_id)
      when is_binary(owner) and is_binary(id) and is_binary(adventure_id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         %StoredDraft{draft: bin} <- Repo.one(owned(owner, id)),
         %Draft{adventure_id: ^adventure_id} = draft <- decode(bin) do
      {:ok, upgrade(draft)}
    else
      _ -> :error
    end
  end

  @doc """
  The latest unfinished draft of `owner` for `adventure_id`, as `{id, draft}`,
  or `nil`. A creation talk that ended without agreement is finished (it only
  offers "Begin again"), so it is skipped.
  """
  @spec latest(String.t(), String.t()) :: {Ecto.UUID.t(), Draft.t()} | nil
  def latest(owner, adventure_id) when is_binary(owner) and is_binary(adventure_id) do
    from(d in StoredDraft,
      where: d.owner == ^owner and d.adventure_id == ^adventure_id,
      order_by: [desc: d.updated_at],
      limit: ^@recent
    )
    |> Repo.all()
    |> Enum.find_value(fn %StoredDraft{id: id, draft: bin} ->
      with %Draft{adventure_id: ^adventure_id} = draft <- decode(bin),
           draft = upgrade(draft),
           false <- dead?(draft) do
        {id, draft}
      else
        _ -> nil
      end
    end)
  end

  @doc "Deletes the row `id` of `owner`. Other rows are kept. No owner or no id: nothing to delete."
  @spec delete(String.t() | nil, Ecto.UUID.t() | nil) :: :ok
  def delete(owner, id) when is_binary(owner) and is_binary(id) do
    Repo.delete_all(owned(owner, id))
    :ok
  end

  def delete(_owner, _id), do: :ok

  defp owned(owner, id), do: from(d in StoredDraft, where: d.owner == ^owner and d.id == ^id)

  defp dead?(%Draft{conversation: %Conversation{agreed: nil} = talk}),
    do: Conversation.closed?(talk)

  defp dead?(%Draft{}), do: false

  # Only terms that use existing atoms decode. A bad term gives nil.
  defp decode(bin) do
    :erlang.binary_to_term(bin, [:safe])
  rescue
    ArgumentError -> nil
  end

  # A draft saved before a new field gets the default of that field.
  defp upgrade(%Draft{} = draft) do
    defaults = Map.from_struct(%Draft{adventure_id: draft.adventure_id, seed_key: draft.seed_key})
    struct(Draft, Map.merge(defaults, Map.from_struct(draft)))
  end
end
