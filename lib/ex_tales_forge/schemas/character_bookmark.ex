defmodule TalesForge.Schemas.CharacterBookmark do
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
    belongs_to :character, TalesForge.Schemas.GameCharacter
    belongs_to :turn, TalesForge.Schemas.Turn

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
