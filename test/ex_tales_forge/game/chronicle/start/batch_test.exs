defmodule TalesForge.Game.Chronicle.Start.BatchTest do
  @moduledoc """
  Issue #1284: a new Tin Valley game writes its starting chronicle facts in
  one batch insert, in the order that `Start.facts/2` gives, as `seq` order.
  """
  use TalesForge.DataCase, async: true

  import Ecto.Query

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Start
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions

  test "a new Tin Valley game writes its starting facts in one batch, in seq order" do
    test_pid = self()
    handler = {__MODULE__, make_ref()}

    :ok =
      :telemetry.attach(
        handler,
        [:tales_forge, :repo, :query],
        fn _event, _measurements, %{query: query, params: params}, _config ->
          if String.starts_with?(query, "INSERT INTO \"session_events\"") do
            send(test_pid, {:session_events_insert, query, params})
          end
        end,
        nil
      )

    {:ok, session} = Sessions.create_session(%{name: "Batch", adventure_id: "tin_valley"})
    :telemetry.detach(handler)

    # Other async tests insert session events too; count only this session's.
    session_id = Ecto.UUID.dump!(session.id)

    inserts =
      collect_inserts([])
      |> Enum.filter(fn {_query, params} -> session_id in params end)

    assert length(inserts) == 1
    # One multi-row INSERT: each row binds the session id once.
    [{query, params}] = inserts
    assert Enum.count(params, &(&1 == session_id)) == length(Start.facts(session.id, []))
    assert query =~ "VALUES"

    expected = Start.facts(session.id, [])
    assert length(expected) > 300

    stored =
      Repo.all(
        from e in SessionEvent,
          where: e.game_session_id == ^session.id and e.kind == "chronicle.fact",
          order_by: fragment("seq"),
          select: {fragment("seq"), e.payload, e.tick, e.player_aware}
      )

    assert Enum.map(stored, fn {_seq, payload, _tick, _aware} -> payload end) == expected

    assert Enum.all?(stored, fn {_seq, _payload, tick, aware} ->
             tick == 0 and aware == false
           end)

    seqs = Enum.map(stored, fn {seq, _payload, _tick, _aware} -> seq end)
    assert seqs == Enum.sort(seqs)
    assert length(Enum.uniq(seqs)) == length(seqs)

    assert Enum.map(Chronicle.load(session.id), & &1.payload) == expected
  end

  defp collect_inserts(acc) do
    receive do
      {:session_events_insert, query, params} -> collect_inserts([{query, params} | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end
end
