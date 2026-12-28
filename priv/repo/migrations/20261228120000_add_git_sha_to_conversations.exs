defmodule TalesForge.Repo.Migrations.AddGitShaToConversations do
  use Ecto.Migration

  # Issue #1334: each off-game admin conversation records the deployed commit
  # of the code that ran it. No backfill: older conversations stay nil.
  def change do
    alter table(:conversations) do
      add :git_sha, :string
    end
  end
end
