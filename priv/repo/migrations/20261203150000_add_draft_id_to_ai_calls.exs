defmodule TalesForge.Repo.Migrations.AddDraftIdToAiCalls do
  use Ecto.Migration

  # Character creation slice 2c: the creation GM's calls (purpose `creation_gm`)
  # have no game session yet, so they are tagged with the id of the player's
  # character draft (`character_drafts.id`) and the draft spend cap sums by it.
  #
  # Additive only: a nullable column, a partial index, no backfill, no change to
  # a row that exists. There is no foreign key on purpose: the draft row is
  # deleted when the tale begins, and the cost rows must keep their tag.
  # `mix ecto.rollback` removes both again.
  def change do
    alter table(:ai_calls) do
      add :draft_id, :binary_id
    end

    create index(:ai_calls, [:draft_id], where: "draft_id IS NOT NULL")
  end
end
