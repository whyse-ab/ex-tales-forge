defmodule TalesForge.Characters.Drafts do
  @moduledoc """
  The server keeps the character drafts of each player, one row each
  (`character_drafts`), so a reload keeps the creation talk.

  A player may have several unfinished drafts for one adventure, and "New
  character" always starts a new one. The row is made on the first save
  (`save/3` with no id), never by a page visit, and each later save updates
  that row. Old drafts are kept; only the draft that begins a tale is deleted
  (`claim/2`, by id and only over the stamp the page saw).

  Every read or write takes the `owner` as well as the id, so a player can
  never reach another player's draft. The id is also the key of the creation
  GM's spend cap (`TalesForge.AI.Calls.Draft`).

  `owner` is the signed-in player (the GitHub login, or the email). The
  queries are in `TalesForge.Characters.Drafts.Store`; the creation page saves
  only over the version it last saw (`put/3`, `TalesForge.Characters.Drafts.Guarded`).
  """

  alias TalesForge.Characters.Creation.Draft
  alias TalesForge.Characters.Drafts.{Claim, Guarded, Store}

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
end

defmodule TalesForge.Characters.Drafts.Claim do
  @moduledoc """
  Taking a draft row away for the tale that begins from it, only while the row
  still has the stamp the writer last saw (`TalesForge.Characters.Drafts.Guarded`):
  a compare-and-set delete on `updated_at`, with no migration.

  Call it inside the transaction that makes the session
  (`TalesForge.Characters.Creation.Begin.Session`), so a stale row leaves no
  session behind.
  """

  import Ecto.Query, only: [from: 2]

  alias TalesForge.Characters.Drafts.{Guarded, StoredDraft}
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

defmodule TalesForge.Characters.Drafts.Guarded do
  @moduledoc """
  Saving a draft row only over the version the writer last saw: a
  compare-and-set on the row's `updated_at` (microseconds), with no
  migration. The creation page (`TalesForgeWeb.CreationLive.Keep`) keeps the
  stamp it last read or wrote; a writer that is behind (a GM answer from a
  socket that a reconnect replaced, a second tab) gets `:stale` and the
  fresh row instead of writing over it.

  Like `TalesForge.Characters.Drafts.Store`, every query takes the owner, so a
  player never reaches another player's row.
  """

  import Ecto.Query, only: [from: 2]

  alias TalesForge.Characters.Creation.Draft
  alias TalesForge.Characters.Drafts.{StoredDraft, Term}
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

defmodule TalesForge.Characters.Drafts.Listing do
  @moduledoc "The open drafts of one owner, for the home page (`TalesForge.Turn.Tales`)."

  import Ecto.Query, only: [from: 2]

  alias TalesForge.Characters.Creation.Draft
  alias TalesForge.Characters.Drafts.StoredDraft
  alias TalesForge.Characters.Drafts.Term
  alias TalesForge.Repo

  # The home page shows five and "Show older tales" reveals the rest, so a few
  # more than that are enough.
  @max 20

  @doc """
  The owner's open drafts as `{id, draft, updated_at}`, last saved first. A row
  that no longer decodes is left out.
  """
  @spec owned(String.t()) :: [{Ecto.UUID.t(), Draft.t(), DateTime.t()}]
  def owned(owner) when is_binary(owner) do
    from(d in StoredDraft, where: d.owner == ^owner, order_by: [desc: d.updated_at], limit: @max)
    |> Repo.all()
    |> Enum.flat_map(fn %StoredDraft{} = row ->
      case Term.open(row.draft, row.adventure_id) do
        {:ok, draft} -> [{row.id, draft, row.updated_at}]
        :error -> []
      end
    end)
  end
end

defmodule TalesForge.Characters.Drafts.Store do
  @moduledoc """
  The queries behind `TalesForge.Characters.Drafts`, which has the documented
  API. A draft is one row (`character_drafts`) with its own id; every read or
  write takes the owner as well as the id, so a player never reaches another
  player's draft.
  """

  import Ecto.Query, only: [from: 2]

  alias TalesForge.Characters.Creation.Draft
  alias TalesForge.Characters.Drafts.StoredDraft
  alias TalesForge.Characters.Drafts.Term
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
        draft: Term.encode(draft),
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
    set = [draft: Term.encode(draft), updated_at: DateTime.utc_now()]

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
         %StoredDraft{draft: bin} <- Repo.one(owned(owner, id)) do
      Term.open(bin, adventure_id)
    else
      _ -> :error
    end
  end

  @doc """
  The latest draft of `owner` for `adventure_id`, as `{id, draft}`, or `nil`.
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
      case Term.open(bin, adventure_id) do
        {:ok, draft} -> {id, draft}
        :error -> nil
      end
    end)
  end

  defp owned(owner, id), do: from(d in StoredDraft, where: d.owner == ^owner and d.id == ^id)
end
