defmodule TalesForge.Repo.Migrations.DropCharacterInventoryAndCoins do
  @moduledoc """
  Issue #921: the fact ledger is the only store of inventory, stock and
  purses. The starting goods and coins of a character come from its
  `definition`, so the `inventory` and `coins` columns of `characters` go.
  Old save data is not migrated (hobby project).
  """
  use Ecto.Migration

  def change do
    alter table(:characters) do
      remove :inventory, :map, null: false, default: fragment("'[]'::jsonb")
      remove :coins, :map, null: false, default: %{}
    end
  end
end
