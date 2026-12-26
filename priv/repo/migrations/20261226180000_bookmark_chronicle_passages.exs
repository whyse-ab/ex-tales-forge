defmodule TalesForge.Repo.Migrations.BookmarkChroniclePassages do
  use Ecto.Migration

  # Issue #1095: a bookmark points at a GM turn or at a chronicle story entry
  # (`session_events`), exactly one of the two. The down step drops the
  # chronicle bookmarks, so `turn_id` can be required again.
  def up do
    alter table(:character_bookmarks) do
      add :session_event_id,
          references(:session_events, type: :binary_id, on_delete: :delete_all)

      modify :turn_id, :binary_id, null: true, from: {:binary_id, null: false}
    end

    create constraint(:character_bookmarks, :character_bookmarks_one_passage,
             check: "(turn_id IS NULL) <> (session_event_id IS NULL)"
           )

    create unique_index(:character_bookmarks, [:character_id, :session_event_id],
             where: "session_event_id IS NOT NULL"
           )
  end

  def down do
    execute "DELETE FROM character_bookmarks WHERE session_event_id IS NOT NULL"

    drop unique_index(:character_bookmarks, [:character_id, :session_event_id],
           where: "session_event_id IS NOT NULL"
         )

    drop constraint(:character_bookmarks, :character_bookmarks_one_passage)

    alter table(:character_bookmarks) do
      remove :session_event_id
      modify :turn_id, :binary_id, null: false, from: {:binary_id, null: true}
    end
  end
end
