defmodule TalesForge.Repo.Migrations.CreateConversations do
  use Ecto.Migration

  # Issue #1316: off-game conversations between two characters, stored apart
  # from player games.
  def change do
    create table(:conversations, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :adventure_id, :string, null: false
      add :scenario, :map, null: false
      add :setups, :map, null: false
      add :prompts, {:array, :map}, null: false, default: []
      add :lines, {:array, :map}, null: false, default: []
      add :status, :string, null: false
      add :stop_reason, :string
      add :error, :string
      add :finished_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:conversations, [:inserted_at])
  end
end
