defmodule TalesForge.DropWorkflowLeftoversMigrationTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.Repo

  @migration "priv/repo/migrations/20261216080000_drop_workflow_leftovers.exs"

  @module TalesForge.Repo.Migrations.DropWorkflowLeftovers

  # Another test or the migrator can load the module first. Load it again only if not loaded.
  setup_all do
    unless Code.ensure_loaded?(@module), do: Code.require_file(@migration)
    %{mod: @module}
  end

  # The test DB has already run the migration. Recreate a prod-like schema
  # `workflow` inside the sandbox transaction (rolled back after each test):
  # a table that uses an enum type, like the old Workflow Oban tables.
  setup do
    Repo.query!("CREATE SCHEMA workflow")
    Repo.query!("CREATE TYPE workflow.oban_job_state AS ENUM ('available', 'completed')")

    Repo.query!(
      "CREATE TABLE workflow.oban_jobs (id bigserial PRIMARY KEY, state workflow.oban_job_state)"
    )

    :ok
  end

  defp exists?(sql) do
    %{rows: [[found]]} = Repo.query!(sql)
    found
  end

  test "drops the schema workflow with its tables and types, and keeps the public Oban tables",
       %{mod: mod} do
    Enum.each(mod.statements(), &Repo.query!/1)

    refute exists?("SELECT EXISTS (SELECT 1 FROM pg_namespace WHERE nspname = 'workflow')")
    assert exists?("SELECT to_regclass('public.oban_jobs') IS NOT NULL")
    assert exists?("SELECT to_regclass('public.oban_peers') IS NOT NULL")
  end
end
