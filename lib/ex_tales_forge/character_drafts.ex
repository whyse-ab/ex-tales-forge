defmodule TalesForge.CharacterDrafts do
  @moduledoc """
  The server keeps the character drafts of each player, one row each
  (`character_drafts`), so a reload keeps the creation talk.

  A player may have several unfinished drafts for one adventure, and "New
  character" always starts a new one. The row is made on the first save
  (`save/3` with no id), never by a page visit, and each later save updates
  that row. Old drafts are kept; only the draft that begins a tale is deleted
  (`delete/2`, by id).

  Every read or write takes the `owner` as well as the id, so a player can
  never reach another player's draft. The id is also the key of the creation
  GM's spend cap (`TalesForge.AICalls.Draft`).

  `owner` is the signed-in player (the GitHub login, or the email). The
  queries are in `TalesForge.CharacterDrafts.Store`; the creation page saves
  only over the version it last saw (`put/3`, `TalesForge.CharacterDrafts.Guarded`).
  """

  alias TalesForge.CharacterCreation.Draft
  alias TalesForge.CharacterDrafts.{Claim, Guarded, Store}

  @doc "Saves `draft` in the row `{owner, id}` only while it still has the stamp `seen` (`Guarded.put/3`)."
  @spec put({String.t() | nil, Ecto.UUID.t() | nil}, Draft.t(), Guarded.stamp() | nil) ::
          {:ok, Ecto.UUID.t() | nil, Guarded.stamp() | nil} | {:stale, Draft.t(), Guarded.stamp()}
  defdelegate put(row, draft, seen), to: Guarded

  @doc "Takes the row away for the tale that begins from it, only while it has the stamp `seen` (`Claim.take/2`)."
  @spec claim({String.t() | nil, Ecto.UUID.t() | nil}, Guarded.stamp() | nil) :: :ok | :stale
  defdelegate claim(row, seen), to: Claim, as: :take

  @doc "Like `fetch/3`, with the row's stamp for `put/3` (`Guarded.fetch/3`)."
  @spec fetch_stamped(String.t(), String.t(), String.t()) ::
          {:ok, Draft.t(), Guarded.stamp()} | :error
  defdelegate fetch_stamped(owner, id, adventure_id), to: Guarded, as: :fetch

  @doc "Stores `draft` as a new row for `owner` and returns its id."
  @spec create(String.t(), Draft.t()) :: {:ok, Ecto.UUID.t()}
  defdelegate create(owner, draft), to: Store

  @doc "Replaces the draft in the row `id` of `owner`. `:error` when `owner` has no such row."
  @spec update(String.t(), Ecto.UUID.t(), Draft.t()) :: :ok | :error
  defdelegate update(owner, id, draft), to: Store

  @doc """
  Saves `draft` for `owner`: into the row `id`, or into a new row when `id` is
  `nil` or the row is gone (for example the tale began in another tab). Returns
  the row's id, a new one in those cases (`nil` when there is no owner, so
  nothing is kept).
  """
  @spec save(String.t() | nil, Ecto.UUID.t() | nil, Draft.t()) :: {:ok, Ecto.UUID.t() | nil}
  defdelegate save(owner, id, draft), to: Store

  @doc """
  The draft in the row `id` of `owner`, for `adventure_id`. `:error` when the
  id is not a UUID, the row is missing or another player's, or it holds another
  adventure.
  """
  @spec fetch(String.t(), String.t(), String.t()) :: {:ok, Draft.t()} | :error
  defdelegate fetch(owner, id, adventure_id), to: Store

  @doc """
  The latest draft of `owner` for `adventure_id`, as `{id, draft}`, or `nil`.
  """
  @spec latest(String.t(), String.t()) :: {Ecto.UUID.t(), Draft.t()} | nil
  defdelegate latest(owner, adventure_id), to: Store

  @doc "Deletes the row `id` of `owner`. Other rows are kept. No owner or no id: nothing to delete."
  @spec delete(String.t() | nil, Ecto.UUID.t() | nil) :: :ok
  defdelegate delete(owner, id), to: Store
end
