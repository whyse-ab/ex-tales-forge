defmodule TalesForge.Characters.Bookmarks.Bookmark do
  @moduledoc """
  Ecto schema: a GM passage the player marked, one row per character and turn
  (`turns.id`; the story entry is `entries-<turn_id>-gm`). It holds no text:
  the excerpt is read from the turn when the list is shown.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "character_bookmarks" do
    belongs_to :character, TalesForge.Characters.Schemas.GameCharacter
    belongs_to :turn, TalesForge.Game.Schemas.Turn

    timestamps(type: :utc_datetime, updated_at: false)
  end

  @doc "The changeset of a new bookmark: its character and turn are required."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(bookmark, attrs) do
    bookmark
    |> cast(attrs, [:character_id, :turn_id])
    |> validate_required([:character_id, :turn_id])
    |> assoc_constraint(:character)
    |> assoc_constraint(:turn)
    |> unique_constraint([:character_id, :turn_id])
  end
end

defmodule TalesForge.Characters.Bookmarks do
  @moduledoc """
  The passages a player marked in the story (Living Manuscript slice 6): one
  `character_bookmarks` row per player character and GM turn. This is the one
  place that decides what may be marked: the turn must belong to the character's
  own session and have narrative text. Nothing here knows about LiveView; the
  page checks that the bookmark belongs to the player first.

  The list's excerpt is read from the turn each time and is never stored.
  """

  import Ecto.Query

  alias TalesForge.Characters.Bookmarks.Bookmark
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo

  @excerpt_chars 120

  @doc "The id of the session's player character row, or nil."
  @spec character_id(Ecto.UUID.t()) :: Ecto.UUID.t() | nil
  def character_id(session_id) do
    GameCharacter
    |> where([c], c.game_session_id == ^session_id and c.controller in ~w(player bot))
    |> order_by([c], asc: c.slug)
    |> limit(1)
    |> select([c], c.id)
    |> Repo.one()
  end

  @doc """
  Marks the GM passage of `turn_id` for the character, or unmarks it when it
  was marked. `{:error, :not_found}` when the turn is not one of the
  character's own session or has no narrative.
  """
  @spec toggle(Ecto.UUID.t(), String.t()) ::
          {:ok, :added | :removed, Turn.t()} | {:error, :not_found}
  def toggle(character_id, turn_id) do
    with {:ok, turn} <- fetch(character_id, turn_id) do
      {:ok, flip(character_id, turn), turn}
    end
  end

  defp flip(character_id, turn) do
    {removed, _} =
      Bookmark
      |> where([b], b.character_id == ^character_id and b.turn_id == ^turn.id)
      |> Repo.delete_all()

    if removed > 0 do
      :removed
    else
      Repo.insert!(%Bookmark{character_id: character_id, turn_id: turn.id},
        on_conflict: :nothing
      )

      :added
    end
  end

  @doc "The turn if it is a markable GM passage of the character's own session."
  @spec fetch(Ecto.UUID.t(), String.t()) :: {:ok, Turn.t()} | {:error, :not_found}
  def fetch(character_id, turn_id) do
    with {:ok, turn_id} <- Ecto.UUID.cast(turn_id),
         %Turn{} = turn <- Repo.one(own_turn(character_id, turn_id)) do
      {:ok, turn}
    else
      _ -> {:error, :not_found}
    end
  end

  @doc "The turn if the character has marked it (and still owns it)."
  @spec fetch_marked(Ecto.UUID.t(), String.t()) :: {:ok, Turn.t()} | {:error, :not_found}
  def fetch_marked(character_id, turn_id) do
    with {:ok, turn} <- fetch(character_id, turn_id),
         true <- marked?(character_id, turn.id) do
      {:ok, turn}
    else
      _ -> {:error, :not_found}
    end
  end

  defp marked?(character_id, turn_id) do
    Repo.exists?(
      from b in Bookmark,
        where: b.character_id == ^character_id and b.turn_id == ^turn_id
    )
  end

  defp own_turn(character_id, turn_id) do
    from t in Turn,
      join: c in GameCharacter,
      on: c.game_session_id == t.game_session_id,
      where: c.id == ^character_id and c.controller in ~w(player bot),
      where: t.id == ^turn_id and not is_nil(t.narrative) and t.narrative != ""
  end

  @doc "The ids of the turns the character marked."
  @spec marked_ids(Ecto.UUID.t()) :: MapSet.t(String.t())
  def marked_ids(character_id) do
    Bookmark
    |> where([b], b.character_id == ^character_id)
    |> select([b], b.turn_id)
    |> Repo.all()
    |> MapSet.new()
  end

  @doc """
  The character's bookmarks in story order: `%{turn_id, turn_number, excerpt}`.
  The excerpt is the start of the turn's narrative, read now.
  """
  @spec list(Ecto.UUID.t()) :: [map()]
  def list(character_id) do
    Repo.all(
      from b in Bookmark,
        join: t in assoc(b, :turn),
        where: b.character_id == ^character_id,
        order_by: [asc: t.turn_number],
        select: {t.id, t.turn_number, t.narrative}
    )
    |> Enum.map(fn {id, number, text} ->
      %{turn_id: id, turn_number: number, excerpt: excerpt(text)}
    end)
  end

  @doc """
  The start of a narrative on one line, at most #{@excerpt_chars} characters.

      iex> TalesForge.Characters.Bookmarks.excerpt("Osric  waves\\nyou in.")
      "Osric waves you in."
      iex> String.length(TalesForge.Characters.Bookmarks.excerpt(String.duplicate("a ", 200)))
      121
  """
  @spec excerpt(String.t() | nil) :: String.t()
  def excerpt(text) when is_binary(text) do
    line = text |> String.split() |> Enum.join(" ")

    if String.length(line) > @excerpt_chars,
      do: String.slice(line, 0, @excerpt_chars) <> "…",
      else: line
  end

  def excerpt(_text), do: ""
end
