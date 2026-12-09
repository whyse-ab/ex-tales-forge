defmodule TalesForge.Repo.Migrations.AddTurnRecords do
  use Ecto.Migration

  # Card A1b: record the turn fully. One `turn_records` row per turn holds the
  # GM prompt and the characters' purses after the turn. Each session event
  # also gets the number of the turn that wrote it.
  #
  # Additive only: a new table and a nullable column with an index, no backfill,
  # no change to a row that exists. Events that were written before this
  # migration keep a nil turn number. `mix ecto.rollback` removes both.
  def change do
    create table(:turn_records, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :game_session_id, references(:game_sessions, type: :binary_id, on_delete: :delete_all),
        null: false

      add :turn_number, :integer, null: false
      add :gm_prompt, :map, null: false, default: %{}
      add :npc_purses, :map, null: false, default: %{}

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create unique_index(:turn_records, [:game_session_id, :turn_number])

    alter table(:session_events) do
      add :turn_number, :integer
    end

    create index(:session_events, [:game_session_id, :turn_number])
  end
end
