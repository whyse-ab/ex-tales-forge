defmodule TalesForge.Repo.Migrations.CreateHooksTold do
  @moduledoc """
  Hooks told once (issue 899, decision 0031). One `hooks_told` row is the
  fact "this NPC told this player character about this hook". The game
  writes it after the GM call (`TalesForge.Game.HooksTold`).

  Additive only: a new table, no backfill. `mix ecto.rollback` removes it.
  """
  use Ecto.Migration

  def change do
    create table(:hooks_told, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :npc_character_id, references(:characters, type: :binary_id, on_delete: :delete_all),
        null: false

      add :player_character_id,
          references(:characters, type: :binary_id, on_delete: :delete_all),
          null: false

      add :hook_id, :string, null: false

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create unique_index(:hooks_told, [:player_character_id, :npc_character_id, :hook_id])
  end
end
