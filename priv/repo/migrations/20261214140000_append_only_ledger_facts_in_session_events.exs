defmodule TalesForge.Repo.Migrations.AppendOnlyLedgerFactsInSessionEvents do
  use Ecto.Migration

  # Spike #914: the engine's fact ledger lives in session_events, as its own
  # kinds `ledger.fact` and `ledger.refusal` (decision 0025). `seq` orders the
  # rows of the ledger. An accepted command appends its facts and uses one game
  # time tick; a refused command appends only a refusal fact and uses no tick.
  # Facts are only added: the trigger rejects an update of a ledger row. Other
  # session events can still change. Deletes stay open, because deleting a game
  # session deletes its events.
  def up do
    alter table(:session_events) do
      add :seq, :bigserial
    end

    execute """
    CREATE FUNCTION session_events_append_only() RETURNS trigger AS $$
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
  end

  def down do
    execute "DROP TRIGGER session_events_append_only ON session_events"
    execute "DROP FUNCTION session_events_append_only()"

    alter table(:session_events) do
      remove :seq
    end
  end
end
