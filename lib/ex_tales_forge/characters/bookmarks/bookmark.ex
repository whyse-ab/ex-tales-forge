defmodule TalesForge.Characters.Bookmarks.Bookmark do
  @moduledoc """
  Ecto schema: a GM passage the player marked, one row per character and passage.
  A passage is a turn or a chronicle story entry, exactly one of the two. It holds
  no text: the excerpt is read from the stored prose when the list is shown.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "character_bookmarks" do
    belongs_to :character, TalesForge.Characters.Schemas.GameCharacter
    belongs_to :turn, TalesForge.Game.Schemas.Turn
    belongs_to :session_event, TalesForge.Game.Schemas.SessionEvent

    timestamps(type: :utc_datetime, updated_at: false)
  end

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(bookmark, attrs) do
    bookmark
    |> cast(attrs, [:character_id, :turn_id, :session_event_id])
    |> validate_required([:character_id])
    |> assoc_constraint(:character)
    |> assoc_constraint(:turn)
    |> assoc_constraint(:session_event)
    |> unique_constraint([:character_id, :turn_id])
    |> unique_constraint([:character_id, :session_event_id])
    |> check_constraint(:turn_id, name: :character_bookmarks_one_passage)
  end
end
