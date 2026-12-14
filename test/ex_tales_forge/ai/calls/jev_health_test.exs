defmodule TalesForge.AI.Calls.JevHealthTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.AI.Calls.JevHealth
  alias TalesForge.Schemas.AICall

  @now ~U[2026-12-04 12:00:00Z]

  defp turn_row(path, reason, hours_ago \\ 1) do
    Repo.insert!(%AICall{
      purpose: "turn.intent",
      call_type: "function",
      model: "elixir",
      status: "ok",
      latency_ms: 1,
      meta: %{"path" => path, "reason" => reason},
      inserted_at: DateTime.add(@now, -hours_ago * 3600, :second)
    })
  end

  defp jev_row(error_type, hours_ago \\ 1) do
    Repo.insert!(%AICall{
      purpose: "creation_read",
      call_type: "jev",
      model: "jev-1.13.0",
      status: "error",
      latency_ms: 150,
      meta: %{"error_type" => error_type, "error" => "status 401"},
      inserted_at: DateTime.add(@now, -hours_ago * 3600, :second)
    })
  end

  defp turns(path, reason, n), do: for(_ <- 1..n, do: turn_row(path, reason))

  test "no calls: nothing measured, no alert" do
    assert %{jev: 0, alias: 0, fallback: 0, auth_errors: 0, fallback_rate: nil, alert?: false} =
             JevHealth.summary(@now)
  end

  test "20% is the limit: over it alerts, at it does not" do
    turns("jev", "ok", 4)
    turns("fallback", "timeout", 1)
    assert %{fallback_rate: 0.2, alert?: false} = JevHealth.summary(@now)

    turn_row("fallback", "server_error")
    assert %{jev: 4, fallback: 2, alert?: true} = JevHealth.summary(@now)
  end

  test "four fallbacks are under the minimum of 5: no rate, no alert" do
    turns("fallback", "timeout", 4)
    assert %{fallback_rate: nil, alert?: false} = JevHealth.summary(@now)
  end

  test "alias turns are counted but are not part of the rate" do
    turns("alias", "switch_off", 20)
    turns("jev", "ok", 5)
    assert %{alias: 20, jev: 5, fallback_rate: rate, alert?: false} = JevHealth.summary(@now)
    assert rate == 0.0
  end

  test "any auth error alerts" do
    jev_row("auth")
    assert %{auth_errors: 1, alert?: true} = JevHealth.summary(@now)
  end

  test "a missing key or an open circuit on a turn is an auth error too" do
    turn_row("fallback", "no_key")
    turn_row("fallback", "circuit_open")
    assert %{auth_errors: 2, alert?: true} = JevHealth.summary(@now)
  end

  test "a timeout row is not an auth error" do
    jev_row("timeout")
    assert %{auth_errors: 0, alert?: false} = JevHealth.summary(@now)
  end

  test "rows older than 24 hours do not count" do
    jev_row("auth", 25)
    turn_row("fallback", "auth", 30)
    assert %{auth_errors: 0, fallback: 0, alert?: false} = JevHealth.summary(@now)
  end

  test "an unrecognised INTENT_JEV alerts, even with no calls" do
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :intent_jev_invalid) end)
    Application.put_env(:ex_tales_forge, :intent_jev_invalid, "shadow")

    assert %{invalid_intent_jev: "shadow", alert?: true} = JevHealth.summary(@now)
  end
end
