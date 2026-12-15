defmodule TalesForge.Repo.Migrations.AppendOnlyChronicleFactsInSessionEvents do
  use Ecto.Migration

  # Issue #948 (decision 0039): the fact ledger is the Chronicle. Its stored
  # kinds are `chronicle.fact` and `chronicle.refusal`. The append-only
  # trigger now protects the new kinds. The old `ledger.fact` and
  # `ledger.refusal` rows are deleted (hobby mode: old saves start their
  # chronicle empty). The trigger allows deletes.
  def up do
    execute "DROP TRIGGER session_events_append_only ON session_events"

    execute """
    CREATE OR REPLACE FUNCTION session_events_append_only() RETURNS trigger AS $$
    BEGIN
      RAISE EXCEPTION 'chronicle rows are append-only: % is not allowed', TG_OP;
    END;
    $$ LANGUAGE plpgsql
    """

    execute """
    CREATE TRIGGER session_events_append_only
    BEFORE UPDATE ON session_events
    FOR EACH ROW
    WHEN (OLD.kind IN ('chronicle.fact', 'chronicle.refusal'))
    EXECUTE FUNCTION session_events_append_only()
    """

    execute "DELETE FROM session_events WHERE kind IN ('ledger.fact', 'ledger.refusal')"
  end

  # The deleted rows do not come back. Down puts back the trigger on the old
  # kinds and deletes the chronicle rows, so no unprotected rows stay.
  def down do
    execute "DROP TRIGGER session_events_append_only ON session_events"

    execute """
    CREATE OR REPLACE FUNCTION session_events_append_only() RETURNS trigger AS $$
    BEGIN
      RAISE EXCEPTION 'ledger rows are append-only: % is not allowed', TG_OP;
    END;
    $$ LANGUAGE plpgsql
    """

    execute """
    CREATE TRIGGER session_events_append_only
    BEFORE UPDATE ON session_events
    FOR EACH ROW
    WHEN (OLD.kind IN ('ledger.fact', 'ledger.refusal'))
    EXECUTE FUNCTION session_events_append_only()
    """

    execute "DELETE FROM session_events WHERE kind IN ('chronicle.fact', 'chronicle.refusal')"
  end
end
