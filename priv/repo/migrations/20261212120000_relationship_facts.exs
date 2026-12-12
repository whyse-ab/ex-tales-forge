defmodule TalesForge.Repo.Migrations.RelationshipFacts do
  @moduledoc """
  Relationships become Memory facts (issue 853, decision 0012).

  A `character_memories` row of kind `relationship` is one holder's score
  toward one target character. This migration adds the target and the score,
  allows the kind `relationship` and the tier `fact`, keeps one fact per
  holder, target and kind, and copies the old data:

    * `characters.relationships`, keyed by the player character's slug;
    * `characters.runtime["relationship_score"]`, for a row that has no
      entry in `relationships`.

  Each pack NPC gets one fact toward the player character of its session.
  The old `relationship_score` key leaves `runtime`. The `relationships`
  column stays, unused, until a later drop.
  """
  use Ecto.Migration

  def up do
    alter table(:character_memories) do
      add :target_character_id, references(:characters, type: :binary_id, on_delete: :delete_all)
      add :score, :float
    end

    create unique_index(:character_memories, [:character_id, :target_character_id, :kind])

    drop constraint(:character_memories, :character_memories_kind_check)

    create constraint(:character_memories, :character_memories_kind_check,
             check: "kind IN ('memory', 'promise', 'reaction', 'fact', 'relationship')"
           )

    drop constraint(:character_memories, :character_memories_tier_check)

    create constraint(:character_memories, :character_memories_tier_check,
             check: "tier IN ('working', 'short', 'long', 'faded', 'fact')"
           )

    Enum.each(backfill_statements(), &execute/1)
  end

  def down do
    execute "DELETE FROM character_memories WHERE kind = 'relationship'"
    drop constraint(:character_memories, :character_memories_tier_check)

    create constraint(:character_memories, :character_memories_tier_check,
             check: "tier IN ('working', 'short', 'long', 'faded')"
           )

    drop constraint(:character_memories, :character_memories_kind_check)

    create constraint(:character_memories, :character_memories_kind_check,
             check: "kind IN ('memory', 'promise', 'reaction', 'fact')"
           )

    drop index(:character_memories, [:character_id, :target_character_id, :kind])

    alter table(:character_memories) do
      remove :score
      remove :target_character_id
    end
  end

  @doc "The data step as SQL statements, in order (the test runs them too)."
  def backfill_statements do
    [
      """
      INSERT INTO character_memories
        (id, character_id, target_character_id, kind, text, tier, score, inserted_at)
      SELECT gen_random_uuid(), npc.id, pc.id, 'relationship', 'Relationship score', 'fact',
             COALESCE(
               (npc.relationships ->> pc.slug)::float,
               (SELECT value::float FROM jsonb_each_text(npc.relationships) ORDER BY key LIMIT 1),
               (npc.runtime ->> 'relationship_score')::float,
               0.0
             ),
             now()
      FROM characters npc
      JOIN LATERAL (
        SELECT id, slug FROM characters
        WHERE game_session_id = npc.game_session_id AND controller IN ('player', 'bot')
        ORDER BY slug LIMIT 1
      ) pc ON true
      WHERE npc.controller = 'gm' AND npc.origin ->> 'source' = 'pack'
      ON CONFLICT DO NOTHING
      """,
      """
      UPDATE characters SET runtime = runtime - 'relationship_score'
      WHERE runtime ? 'relationship_score'
      """
    ]
  end
end
