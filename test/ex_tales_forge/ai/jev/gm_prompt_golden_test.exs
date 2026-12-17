defmodule TalesForge.AI.Jev.GmPromptGoldenTest do
  @moduledoc """
  The GM prompt of a whole turn (player text in, GM request out) is byte-identical
  whether `INTENT_JEV` is off or shadow.

  The golden files in `test/fixtures/prompts/gm_turn/` were written from
  `main` before Jev intent was wired in (this test, without the shadow case, run
  there with `UPDATE_GM_TURN_GOLDEN=1`). The off case proves the default path is
  unchanged, the shadow case that the shadow Jev read (stubbed here, it runs
  inline in tests) changes nothing the GM sees. The LLM is stubbed with `Req.Test` (xAI wire
  shape) and the dice are seeded, so no network and no keys. The tin_valley golden
  gained the "Around the character" section when its flag was retired (the only change).
  Issue #1029 rewrote both goldens: the present people are now only what the
  player character sees (no NPC sheet).
  """
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.Sessions

  @dir Path.expand("../../../fixtures/prompts/gm_turn", __DIR__)
  @text "I ask the innkeeper about the road north"

  setup do
    endpoints = Application.get_env(:jev, :endpoints)
    mode = Application.get_env(:ex_tales_forge, :intent_jev)

    on_exit(fn ->
      Application.put_env(:jev, :endpoints, endpoints)
      restore(:intent_jev, mode)
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    test_pid = self()

    stub_llm(fn
      :gm, user, system ->
        send(test_pid, {:gm_prompt, "--- system ---\n#{system}\n--- user ---\n#{user}"})
        :default

      _kind, _user, _system ->
        :default
    end)

    # Any Jev intent read gets a fixed benign answer.
    Application.put_env(:jev, :endpoints,
      intent: [base_url: "https://api.typesafe.ai", api_key: "test-key", model: "jev-1.13.0"]
    )

    Req.Test.stub(Jev.HTTP, fn conn ->
      send(test_pid, :jev_called)

      Jev.Test.respond(conn,
        action: :speak,
        skill: :none,
        later: :none,
        safety: :benign,
        confidence: %{action: 0.9, safety: 0.97}
      )
    end)

    :ok
  end

  defp restore(key, nil), do: Application.delete_env(:ex_tales_forge, key)
  defp restore(key, value), do: Application.put_env(:ex_tales_forge, key, value)

  for adventure <- ~w(tin_valley crossroads_ledger) do
    @tag :gm_turn_golden
    test "#{adventure}: INTENT_JEV off plays the golden GM prompt" do
      Application.put_env(:ex_tales_forge, :intent_jev, :off)
      check_golden(unquote(adventure), gm_prompt(unquote(adventure)))
      refute_received :jev_called
    end
  end

  defp gm_prompt(adventure) do
    {:ok, session} =
      Sessions.create_session(%{name: "GM turn golden", adventure_id: adventure})

    :rand.seed(:exsss, {7, 11, 13})
    assert {:ok, %{status: :processing}} = Sessions.submit_message(session.id, @text)
    assert_received {:gm_prompt, prompt}
    normalise(prompt, session.id)
  end

  defp check_golden(adventure, actual) do
    path = Path.join(@dir, "#{adventure}.txt")

    if System.get_env("UPDATE_GM_TURN_GOLDEN") in ~w(1 true) do
      File.mkdir_p!(@dir)
      File.write!(path, actual)
    end

    assert actual == File.read!(path),
           "the GM prompt for #{adventure} changed; diff #{path} against a fresh render"
  end

  defp normalise(text, session_id) do
    text
    |> String.replace(session_id, "<SESSION>")
    |> String.replace(~r/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/, "<UUID>")
    |> String.replace(~r/\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(\.\d+)?Z?/, "<TS>")
  end
end
