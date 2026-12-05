defmodule TalesForge.SpendCapDefaultsTest do
  @moduledoc """
  The terms page promises $1 per tale and $10 per day. In production the caps
  default to those values in `config/runtime.exs` when the secrets are unset,
  and a session stops at the cap.
  """
  use TalesForge.DataCase, async: false

  alias TalesForge.AICalls
  alias TalesForge.GameSessions
  alias TalesForge.Schemas.AICall

  @vars ~w(SECRET_KEY_BASE DATABASE_URL AI_CAP_SESSION_USD AI_CAP_DAY_USD)

  # The caps `config/runtime.exs` sets for `env`, with `vars` in the environment.
  defp caps(env, vars) do
    saved = Map.new(@vars, &{&1, System.get_env(&1)})

    on_exit(fn ->
      Enum.each(saved, fn
        {k, nil} -> System.delete_env(k)
        {k, v} -> System.put_env(k, v)
      end)
    end)

    Enum.each(@vars, &System.delete_env/1)
    System.put_env("SECRET_KEY_BASE", String.duplicate("k", 64))
    System.put_env("DATABASE_URL", "ecto://u:p@localhost/db")
    Enum.each(vars, fn {k, v} -> System.put_env(k, v) end)

    "config/runtime.exs"
    |> Config.Reader.read!(env: env, target: :host)
    |> get_in([:ex_tales_forge, :ai_spend_caps])
  end

  test "production defaults to $1 per session and $10 per day when the secrets are unset" do
    caps = caps(:prod, [])
    assert caps[:session_micro_usd] == 1_000_000
    assert caps[:day_micro_usd] == 10_000_000
  end

  test "the variables override the defaults" do
    caps = caps(:prod, [{"AI_CAP_SESSION_USD", "2.50"}, {"AI_CAP_DAY_USD", "25"}])
    assert caps[:session_micro_usd] == 2_500_000
    assert caps[:day_micro_usd] == 25_000_000
  end

  test "dev keeps the caps off when the variables are unset" do
    caps = caps(:dev, [])
    assert caps[:session_micro_usd] == nil
    assert caps[:day_micro_usd] == nil
  end

  defp with_prod_caps(_) do
    saved = Application.get_env(:ex_tales_forge, :ai_spend_caps)
    on_exit(fn -> Application.put_env(:ex_tales_forge, :ai_spend_caps, saved) end)

    Application.put_env(
      :ex_tales_forge,
      :ai_spend_caps,
      caps(:prod, []) |> Keyword.take([:session_micro_usd, :day_micro_usd])
    )

    :ok
  end

  defp spend!(session_id, micro_usd) do
    TalesForge.Repo.insert!(%AICall{
      game_session_id: session_id,
      purpose: "gm",
      model: "m",
      status: "ok",
      latency_ms: 1,
      cost_micro_usd: micro_usd
    })
  end

  defp session!(owner) do
    GameSessions.create_session(%{adventure_id: "tin_valley", owner: owner})
  end

  describe "who the caps apply to" do
    setup :with_prod_caps

    test "an X player's session stops at $1" do
      {:ok, session} = session!(Ecto.UUID.generate())
      {:ok, other} = session!(Ecto.UUID.generate())

      spend!(session.id, 999_999)
      assert AICalls.check_spend_caps(session.id) == :ok
      spend!(session.id, 1)
      assert AICalls.check_spend_caps(session.id) == {:error, {:session, 1_000_000, 1_000_000}}
      assert AICalls.check_spend_caps(other.id) == :ok
    end

    test "a reviewer session stops at $1" do
      {:ok, session} = session!("reviewer:" <> Ecto.UUID.generate())
      spend!(session.id, 1_000_000)
      assert AICalls.check_spend_caps(session.id) == {:error, {:session, 1_000_000, 1_000_000}}
    end

    test "a team session passes $1 and still stops at the day pool" do
      {:ok, session} = session!("fpahlen")
      spend!(session.id, 1_000_000)
      assert AICalls.check_spend_caps(session.id) == :ok

      spend!(session.id, 9_000_000)
      assert AICalls.check_spend_caps(session.id) == {:error, {:day, 10_000_000, 10_000_000}}
    end

    test "a nil-owner session passes $1 and still stops at the day pool" do
      {:ok, session} = GameSessions.create_session(%{adventure_id: "tin_valley"})
      assert session.owner == nil
      spend!(session.id, 1_000_000)
      assert AICalls.check_spend_caps(session.id) == :ok

      spend!(session.id, 9_000_000)
      assert AICalls.check_spend_caps(session.id) == {:error, {:day, 10_000_000, 10_000_000}}
    end

    test "a nil-owner bot session still stops at $1" do
      {:ok, session} =
        GameSessions.create_session(%{adventure_id: "tin_valley", controller: "bot"})

      assert session.owner == nil
      spend!(session.id, 1_000_000)
      assert AICalls.check_spend_caps(session.id) == {:error, {:session, 1_000_000, 1_000_000}}
    end
  end
end
