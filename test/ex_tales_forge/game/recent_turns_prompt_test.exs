defmodule TalesForge.Game.RecentTurnsPromptTest do
  @moduledoc """
  #848: the GM prompt shows the recent exchange with the NPC, both sides,
  oldest first. It replaces the old "Earlier turns" list and the
  "Gestures already used" list. A repeated gesture is still logged.
  """
  use TalesForge.DataCase, async: false

  import ExUnit.CaptureLog
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.Context
  alias TalesForge.Game.Sessions

  doctest TalesForge.Game.Context.RecentTurns

  setup do
    mode = Application.get_env(:ex_tales_forge, :intent_jev)

    on_exit(fn ->
      if mode,
        do: Application.put_env(:ex_tales_forge, :intent_jev, mode),
        else: Application.delete_env(:ex_tales_forge, :intent_jev)

      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    Application.put_env(:ex_tales_forge, :intent_jev, :off)
    test_pid = self()
    counter = :counters.new(1, [])

    stub_llm(fn
      :gm, user, _system ->
        :counters.add(counter, 1, 1)
        n = :counters.get(counter, 1)
        send(test_pid, {:gm_prompt, n, user})
        %{"narrative" => "Brenna wipes her hands and answers reply #{n}."}

      _kind, _user, _system ->
        :default
    end)

    :ok
  end

  @lines ["I ask about the road", "I ask about the mine", "I order the stew", "I ask the price"]

  test "turn 5 shows both sides of the last 4 turns, in order, once" do
    {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})

    log =
      capture_log(fn ->
        for line <- @lines ++ ["I thank her"],
            do: {:ok, _} = Sessions.submit_message(session.id, line)
      end)

    assert_received {:gm_prompt, 1, first}
    assert_received {:gm_prompt, 5, fifth}

    assert first =~ "## Recent exchange"
    assert first =~ "has not named it yet"

    [_, section] =
      String.split(fifth, "## Recent exchange (oldest first, already told)\n")

    expected =
      @lines
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {line, n} ->
        "- Player: #{line}\n  Reply: Brenna wipes her hands and answers reply #{n}."
      end)

    assert String.starts_with?(section, expected)
    assert length(String.split(fifth, "## Recent exchange")) == 2
    refute fifth =~ "Earlier turns (already resolved)"
    refute fifth =~ "Gestures already used"
    assert log =~ "gm gesture repeated"

    # The NPC the player asks, by the handle of a stranger (decision 0065).
    asked = %{session_id: session.id, npc_hooks: %{ask: %{npc: "innkeep"}}}
    strangers = %{"innkeep" => %{"handle" => "person_8"}}

    assert Context.recent_turns_section(Map.put(asked, :strangers, strangers)) =~
             "## Recent exchange with person_8 (oldest first, already told)\n- Player: I ask about the mine"
  end
end
