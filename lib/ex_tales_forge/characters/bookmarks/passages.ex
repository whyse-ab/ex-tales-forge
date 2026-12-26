defmodule TalesForge.Characters.Bookmarks.Passages do
  @moduledoc """
  The GM passages that a bookmark points at: turns and chronicle story entries.
  `TalesForge.Characters.Bookmarks` reads, marks and lists them through this module.
  """

  import Ecto.Query

  alias TalesForge.Characters.Bookmarks.Bookmark
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.{SessionEvent, Turn}
  alias TalesForge.Repo

  @typedoc "What a GM passage id points at."
  @type passage :: {:turn, Ecto.UUID.t()} | {:chronicle, Ecto.UUID.t()} | :none

  @spec passage(term()) :: passage()
  def passage("chronicle-" <> rest), do: cast_passage(:chronicle, rest)
  def passage(id) when is_binary(id), do: cast_passage(:turn, id)
  def passage(_id), do: :none

  defp cast_passage(kind, id) do
    case Ecto.UUID.cast(String.replace_suffix(id, "-gm", "")) do
      {:ok, uuid} -> {kind, uuid}
      :error -> :none
    end
  end

  @spec passage_id(passage()) :: String.t() | nil
  def passage_id({:turn, id}), do: id
  def passage_id({:chronicle, id}), do: "chronicle-" <> id
  def passage_id(:none), do: nil

  @spec toggle(Ecto.UUID.t(), term()) ::
          {:ok, :added | :removed, Turn.t() | SessionEvent.t()} | {:error, :not_found}
  def toggle(character_id, id) do
    with {:ok, passage} <- fetch(character_id, id) do
      {:ok, flip(character_id, passage), passage}
    end
  end

  defp flip(character_id, passage) do
    row = struct(Bookmark, [{:character_id, character_id}, key(passage)])
    {removed, _} = character_id |> rows(passage) |> Repo.delete_all()

    if removed > 0 do
      :removed
    else
      Repo.insert!(row, on_conflict: :nothing)
      :added
    end
  end

  defp key(%Turn{id: id}), do: {:turn_id, id}
  defp key(%SessionEvent{id: id}), do: {:session_event_id, id}

  defp rows(character_id, passage) do
    {field, id} = key(passage)
    from b in Bookmark, where: b.character_id == ^character_id and field(b, ^field) == ^id
  end

  @spec fetch(Ecto.UUID.t(), term()) ::
          {:ok, Turn.t() | SessionEvent.t()} | {:error, :not_found}
  def fetch(character_id, id) do
    query =
      case passage(id) do
        {:turn, turn_id} -> own_turn(character_id, turn_id)
        {:chronicle, event_id} -> own_chronicle(character_id, event_id)
        :none -> nil
      end

    case query && Repo.one(query) do
      nil -> {:error, :not_found}
      found -> {:ok, found}
    end
  end

  @spec fetch_marked(Ecto.UUID.t(), term()) ::
          {:ok, Turn.t() | SessionEvent.t()} | {:error, :not_found}
  def fetch_marked(character_id, id) do
    with {:ok, passage} <- fetch(character_id, id),
         true <- Repo.exists?(rows(character_id, passage)) do
      {:ok, passage}
    else
      _ -> {:error, :not_found}
    end
  end

  defp own_turn(character_id, turn_id) do
    from t in Turn,
      join: c in GameCharacter,
      on: c.game_session_id == t.game_session_id,
      where: c.id == ^character_id and c.controller in ~w(player bot),
      where: t.id == ^turn_id and not is_nil(t.narrative) and t.narrative != ""
  end

  defp own_chronicle(character_id, event_id) do
    from e in SessionEvent,
      join: c in GameCharacter,
      on: c.game_session_id == e.game_session_id,
      where: c.id == ^character_id and c.controller in ~w(player bot),
      where: e.id == ^event_id and e.kind == "chronicle.entry",
      where: fragment("coalesce(?->>'prose', '') <> ''", e.payload)
  end

  @spec marked_ids(Ecto.UUID.t()) :: MapSet.t(String.t())
  def marked_ids(character_id) do
    Bookmark
    |> where([b], b.character_id == ^character_id)
    |> select(
      [b],
      fragment("coalesce(?::text, 'chronicle-' || ?::text)", b.turn_id, b.session_event_id)
    )
    |> Repo.all()
    |> MapSet.new()
  end

  @spec list(Ecto.UUID.t()) :: [map()]
  def list(character_id) do
    turns =
      from b in Bookmark,
        join: t in assoc(b, :turn),
        where: b.character_id == ^character_id,
        select: %{
          at: t.inserted_at,
          number: t.turn_number,
          seq: 0,
          id: type(t.id, :string),
          text: t.narrative
        }

    chronicle =
      from b in Bookmark,
        join: e in assoc(b, :session_event),
        where: b.character_id == ^character_id,
        select: %{
          at: e.inserted_at,
          number: coalesce(e.turn_number, 0),
          seq: fragment("seq"),
          id: fragment("'chronicle-' || ?::text", e.id),
          text: fragment("?->>'prose'", e.payload)
        }

    turns
    |> union_all(^chronicle)
    |> subquery()
    |> order_by([r], asc: r.at, asc: r.number, asc: r.seq)
    |> Repo.all()
    |> Enum.map(&%{turn_id: &1.id, turn_number: &1.number, text: &1.text})
  end
end
