defmodule TalesForge.Repo.Migrations.CreateCharacterBookmarks do
  use Ecto.Migration

  # Living Manuscript slice 6: a passage the player marks himself. One row per
  # character and GM turn. Additive only (create table, no backfill, no change
  # to an existing table); `mix ecto.rollback` drops it again. The unique index
  # is also the character's lookup (its leading column), so there is no second one.
  def change do
    create table(:character_bookmarks, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :character_id, references(:characters, type: :binary_id, on_delete: :delete_all),
        null: false

      add :turn_id, references(:turns, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create unique_index(:character_bookmarks, [:character_id, :turn_id])
  end
end
