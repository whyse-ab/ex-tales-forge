defmodule TalesForge.Game.PromptOnePlaceTest do
  @moduledoc """
  Decision 0009: one place per fact in a prompt. On turn 3 the GM prompt has
  the current line, the opening text, the place and who is present one time,
  and no list of the people elsewhere. The GM prompt has no NPC memory: it
  gets only what the player character knows (#1029). A memory that the GM
  reply offers is not in the prompt: the GM writes no state. An earlier turn with
  the same words as the current line keeps its reply.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Characters.Store
  alias TalesForge.Game.Sessions

  @blurb "A timber inn at the foot of the tin road. Miners drink here. The valley road runs east toward the cut."
  @line "I ask the innkeeper about the road north"
  @memory "The stranger paid for a room in silver."
  @gm_memory "The stranger asked for an ale."

  setup do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    test_pid = self()

    stub_llm(fn
      :gm, user, system ->
        send(test_pid, {:gm_prompt, "--- system ---\n#{system}\n--- user ---\n#{user}"})

        # An old-style reply: the GM offers a memory, and the engine ignores it.
        updates = [%{"npc_id" => "innkeep", "summary" => @gm_memory}]
        %{"narrative" => "The innkeeper nods.", "npc_memory_updates" => updates}

      :scene, _user, _system ->
        %{"location_name" => "Valley Inn", "narrative" => @blurb <> "\n\nYou push the door open."}

      _kind, _user, _system ->
        :default
    end)

    {:ok, session} = Sessions.create_session(%{name: "One place", adventure_id: "tin_valley"})
    {:ok, _} = Store.add_memory(Store.get_by_slug(session.id, "innkeep"), memory())
    %{session: session}
  end

  test "the GM prompt of turn 3 has each fact one time", %{session: session} do
    prompt = last_prompt(session, ["I order an ale", "I sit by the fire", @line])
    [_opening, per_turn] = String.split(prompt, "## Perceived facts")

    assert count(prompt, @line) == 1
    assert prompt =~ ~s("overall_intent": "#{@line}")
    assert prompt =~ "- Player: I order an ale\n  Reply: The innkeeper nods."
    assert count(prompt, @blurb) == 1
    assert count(prompt, "valley_inn") == 1
    assert count(per_turn, "Valley Inn") == 1
    assert count(prompt, "Present: ") == 1
    assert count(prompt, "rolled sleeves dusted with flour") == 2
    assert count(prompt, "Brenna Holt") == 0
    assert count(prompt, @memory) == 0
    assert count(prompt, @gm_memory) == 0
    refute prompt =~ "## What the NPCs remember"
    refute prompt =~ "Elsewhere"
    refute prompt =~ "Present NPCs:"
    refute prompt =~ "Current location:"
    refute prompt =~ "## NPC Memories"
  end

  test "an earlier turn with the same words keeps its reply", %{session: session} do
    prompt = last_prompt(session, ["I order an ale", @line, @line])

    assert count(prompt, "- Player: #{@line}") == 1
    assert prompt =~ ~s("overall_intent": "#{@line}")
  end

  defp memory, do: %{kind: "memory", text: @memory, about: ["valley_inn"]}

  defp last_prompt(session, lines) do
    Enum.reduce(lines, nil, fn line, _prompt ->
      assert {:ok, _} = Sessions.submit_message(session.id, line)
      assert_received {:gm_prompt, prompt}
      prompt
    end)
  end

  defp count(text, needle), do: length(String.split(text, needle)) - 1
end
