defmodule TalesForge.Repo.Migrations.CreateConversationRounds do
  use Ecto.Migration

  # Issue #1324: setup versions, blind comparison rounds, and automatic judge
  # scores for off-game conversations in admin.
  def change do
    create table(:conversation_setup_versions, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :adventure_id, :string, null: false
      add :character_a_id, :string, null: false
      add :character_b_id, :string, null: false
      add :name, :string, null: false
      add :authored, :boolean, null: false, default: false
      add :entries, :map, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:conversation_setup_versions, [:adventure_id, :character_a_id, :character_b_id])

    create table(:conversation_rounds, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :adventure_id, :string, null: false
      add :character_a_id, :string, null: false
      add :character_b_id, :string, null: false

      add :setup_version_a_id,
          references(:conversation_setup_versions, type: :binary_id, on_delete: :restrict),
          null: false

      add :setup_version_b_id,
          references(:conversation_setup_versions, type: :binary_id, on_delete: :restrict),
          null: false

      add :left_conversation_id,
          references(:conversations, type: :binary_id, on_delete: :restrict),
          null: false

      add :right_conversation_id,
          references(:conversations, type: :binary_id, on_delete: :restrict),
          null: false

      add :choice, :string

      add :winner_setup_version_id,
          references(:conversation_setup_versions, type: :binary_id, on_delete: :nilify_all)

      add :agreement, :string
      add :note, :text
      add :chosen_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:conversation_rounds, [:inserted_at])

    alter table(:conversations) do
      add :round_id, references(:conversation_rounds, type: :binary_id, on_delete: :nilify_all)

      add :setup_version_id,
          references(:conversation_setup_versions, type: :binary_id, on_delete: :nilify_all)

      add :judge_score, :integer
      add :judge_reason, :text
    end

    create index(:conversations, [:round_id])
  end
end
