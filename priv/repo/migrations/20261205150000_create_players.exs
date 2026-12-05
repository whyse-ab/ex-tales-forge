defmodule TalesForge.Repo.Migrations.CreatePlayers do
  @moduledoc """
  X sign-in (builders PR 7, Fredrik's OK 2026-12-05 11:28): the `players` and
  `player_admit_rules` tables, and the owner of a game session.

  The migration also adds the first admit rule as data: X user id 480345779
  (Fredrik, @fpahlen). The code holds no ids.
  """
  use Ecto.Migration

  def change do
    create table(:players, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :status, :string, null: false, default: "waitlisted"
      add :x_user_id, :string, null: false
      add :x_username, :string
      add :x_name, :string
      add :confirmed_email_domain, :string
      add :admit_reason, :string
      add :admitted_at, :utc_datetime
      add :admitted_by, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:players, [:x_user_id])
    create index(:players, [:status])

    create table(:player_admit_rules, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :kind, :string, null: false
      add :value, :string, null: false
      add :note, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:player_admit_rules, [:kind, :value])

    alter table(:game_sessions) do
      add :owner, :string
    end

    create index(:game_sessions, [:owner])

    execute(
      """
      INSERT INTO player_admit_rules (id, kind, value, note, inserted_at, updated_at)
      VALUES (gen_random_uuid(), 'x_user_id', '480345779', 'Fredrik (@fpahlen)', now(), now())
      """,
      "DELETE FROM player_admit_rules WHERE kind = 'x_user_id' AND value = '480345779'"
    )
  end
end
