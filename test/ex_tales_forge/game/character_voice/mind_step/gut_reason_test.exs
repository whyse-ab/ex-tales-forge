defmodule TalesForge.Game.CharacterVoice.MindStep.GutReasonTest do
  @moduledoc """
  #1239 review: `GutReason.resolve/3` builds the Jev text only after the
  `INTENT_JEV`, configured and gate guards, and a failed text build falls
  back to `{nil, "error"}`.
  """
  # async: false - the tests set the global INTENT_JEV switch, the Jev endpoint and the breaker
  use TalesForge.DataCase, async: false

  @moduletag :capture_log

  alias TalesForge.AI.Jev.Breaker
  alias TalesForge.Game.CharacterVoice.MindStep.GutReason

  @questions [gut: %{question: "What?", options: [{"threat", "threat"}], none: "None."}]

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    mode = Application.get_env(:ex_tales_forge, :intent_jev)
    breaker = Application.get_env(:ex_tales_forge, :jev_breaker)

    on_exit(fn ->
      Application.put_env(:jev, :endpoints, endpoints)
      restore(:intent_jev, mode)
      restore(:jev_breaker, breaker)
      Breaker.reset()
    end)

    Req.Test.stub(Jev.HTTP, fn _conn -> flunk("Jev called") end)
    :ok
  end

  defp restore(key, nil), do: Application.delete_env(:ex_tales_forge, key)
  defp restore(key, value), do: Application.put_env(:ex_tales_forge, key, value)

  defp with_key do
    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )
  end

  # Sends :built to the test process when GutReason builds the text.
  defp build_text do
    test_pid = self()

    fn ->
      send(test_pid, :built)
      "The character says: hello"
    end
  end

  defp resolve(build \\ nil),
    do: GutReason.resolve(build || build_text(), @questions, Ecto.UUID.generate())

  test "does not build the text when INTENT_JEV is off" do
    with_key()
    Application.put_env(:ex_tales_forge, :intent_jev, :off)

    assert {nil, "INTENT_JEV off"} = resolve()
    refute_received :built
  end

  test "does not build the text when Jev is not configured" do
    Application.put_env(:ex_tales_forge, :intent_jev, :on)

    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: nil, model: "jev-1.13.0"]
    )

    assert {nil, "Jev not configured"} = resolve()
    refute_received :built
  end

  test "does not build the text when the gate refuses" do
    with_key()
    Application.put_env(:ex_tales_forge, :intent_jev, :on)
    Application.put_env(:ex_tales_forge, :jev_breaker, true)
    Breaker.reset()
    assert :opened = Breaker.trip()

    assert {nil, "gate refused (circuit_open)"} = resolve()
    refute_received :built
  end

  test "builds the text once the guards pass" do
    with_key()
    Application.put_env(:ex_tales_forge, :intent_jev, :on)
    Req.Test.stub(Jev.HTTP, &Jev.Test.respond(&1, gut: :o1))

    assert {"threat", nil} = resolve()
    assert_received :built
  end

  test "falls back to {nil, \"error\"} when building the text raises" do
    with_key()
    Application.put_env(:ex_tales_forge, :intent_jev, :on)

    assert {nil, "error"} = resolve(fn -> raise "text build failed" end)
  end
end
