defmodule TalesForge.AICalls.DraftTest do
  use TalesForge.DataCase, async: false

  alias TalesForge.AICalls
  alias TalesForge.AICalls.Draft

  setup do
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :ai_spend_caps) end)
  end

  defp put_caps(caps), do: Application.put_env(:ex_tales_forge, :ai_spend_caps, caps)

  # A creation GM row: no session, tagged with the draft; 10_000 ticks = 1 micro-USD.
  defp record(draft_id, micro_usd) do
    :ok =
      AICalls.record(%{
        draft_id: draft_id,
        purpose: "creation_gm",
        model: "grok-4.3",
        status: "ok",
        latency_ms: 5,
        usage: %{cost_ticks: micro_usd * 10_000}
      })
  end

  test "the rows are tagged with the draft and summed per draft" do
    {draft, other} = {Ecto.UUID.generate(), Ecto.UUID.generate()}
    record(draft, 1000)
    record(draft, 500)
    record(other, 500)

    assert Draft.total_cost(draft) == 1500
    assert Draft.total_cost(other) == 500
    assert Draft.total_cost(Ecto.UUID.generate()) == 0
  end

  test "a draft is not a session: its spend is not a session's spend" do
    draft = Ecto.UUID.generate()
    record(draft, 1000)

    assert AICalls.total_cost_for_session(draft) == 0
    assert AICalls.check_spend_caps(nil) == :ok
  end

  describe "the draft cap" do
    test "is off when the session limit is unset" do
      draft = Ecto.UUID.generate()
      record(draft, 1_000_000)
      assert Draft.check_spend_caps(draft) == :ok
    end

    test "is the session limit applied to the draft's rows, and only that draft's" do
      {draft, other} = {Ecto.UUID.generate(), Ecto.UUID.generate()}
      record(draft, 1500)
      record(other, 500)
      put_caps(session_micro_usd: 1500)

      assert Draft.check_spend_caps(draft) == {:error, {:draft, 1500, 1500}}
      assert Draft.check_spend_caps(other) == :ok
      assert Draft.check_spend_caps(Ecto.UUID.generate()) == :ok
    end

    test "blocks at the limit, not before" do
      draft = Ecto.UUID.generate()
      put_caps(session_micro_usd: 1000)
      record(draft, 999)
      assert Draft.check_spend_caps(draft) == :ok
      record(draft, 1)
      assert Draft.check_spend_caps(draft) == {:error, {:draft, 1000, 1000}}
    end

    test "a call without a draft id only faces the day cap" do
      put_caps(session_micro_usd: 1)
      assert Draft.check_spend_caps(nil) == :ok
    end
  end

  test "the day cap counts every call, drafts and sessions together" do
    draft = Ecto.UUID.generate()
    record(Ecto.UUID.generate(), 1000)
    put_caps(day_micro_usd: 1000)

    assert Draft.check_spend_caps(draft) == {:error, {:day, 1000, 1000}}
    assert Draft.check_spend_caps(nil) == {:error, {:day, 1000, 1000}}
  end
end
