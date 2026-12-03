defmodule TalesForge.Repo.Migrations.CharacterDraftsManyPerAdventure do
  @moduledoc """
  "New character" always starts a fresh draft, so a player may keep several
  drafts for one adventure (`TalesForge.CharacterDrafts`). The unique index on
  `character_drafts (owner, adventure_id)` is swapped for a plain index on the
  same columns (it still serves the lookup of a player's latest draft). No row
  is read or changed.

  `down` is a no-op that only makes sure the plain index exists. It does not
  bring the unique index back: once a player has two drafts for one adventure
  that index cannot be built, and a failing `down` is worse than a missing
  constraint. A real rollback to the unique index needs a dedupe of the table
  first.
  """
  use Ecto.Migration

  def up do
    drop unique_index(:character_drafts, [:owner, :adventure_id])
    create index(:character_drafts, [:owner, :adventure_id])
  end

  def down do
    create_if_not_exists index(:character_drafts, [:owner, :adventure_id])
  end
end
