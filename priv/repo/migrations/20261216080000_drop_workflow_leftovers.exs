defmodule TalesForge.Repo.Migrations.DropWorkflowLeftovers do
  @moduledoc """
  Issue #963: Workflow lives in its own app (whyse-workflow) with its own
  database. This migration drops what is left of the old Workflow board here.

  On a fresh database the tables are in `public`. On prod, an October
  migration moved most of them to the schema `workflow`. So each table is
  dropped in both schemas, then the schema `workflow` goes.

  `down` is irreversible: hobby mode, old data may be dropped (Fredrik,
  2026-12-14).
  """
  use Ecto.Migration

  # The board, chat, image and work-log tables, the collab tables, the inbox
  # and the old magic-link tokens.
  @tables ~w(
    board_ideas board_votes board_comments board_transitions board_links
    board_approvals board_answers board_pings board_deletions board_edits
    board_goals board_goal_votes
    team_chat_threads team_chat_messages team_chat_reads team_images
    work_log_events work_log_entries
    collab_decisions collab_comments collab_docs collab_interests
    inbox_items admin_magic_tokens
  )

  # The other Workflow tables. They exist only in the schema `workflow`.
  # The `public` Oban tables of this app stay.
  @workflow_only_tables ~w(oban_jobs oban_peers push_subscriptions scheduled_runs)

  def up do
    for schema <- ["public", "workflow"], table <- @tables do
      execute ~s(DROP TABLE IF EXISTS "#{schema}"."#{table}" CASCADE)
    end

    for table <- @workflow_only_tables do
      execute ~s(DROP TABLE IF EXISTS "workflow"."#{table}" CASCADE)
    end

    execute ~s(DROP TABLE IF EXISTS "public"."workflow_schema_migrations" CASCADE)
    execute "DROP SCHEMA IF EXISTS workflow"
  end

  def down do
    raise Ecto.MigrationError,
      message: "DropWorkflowLeftovers is irreversible: the old Workflow data is dropped"
  end
end
