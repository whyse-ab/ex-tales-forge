defmodule TalesForge.Game.PromptOnePlaceTest do
  @moduledoc """
  Decision 0009: one place per fact in a prompt. On turn 3 the GM prompt has
  the current line, the opening text, the place, who is present and each NPC
  memory one time, and no list of the people elsewhere. A memory that the GM
  wrote on an earlier turn is in the prompt one time. An earlier turn with
  the same words as the current line keeps its outcome.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.GameCharacter.Store
  alias TalesForge.GameSessions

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

        # The GM writes its memory once: on the first turn, before it can recall it.
        updates =
          if user =~ @gm_memory, do: [], else: [%{"npc_id" => "innkeep", "summary" => @gm_memory}]

        %{"narrative" => "The innkeeper nods.", "npc_memory_updates" => updates}

      :scene, _user, _system ->
        %{"location_name" => "Valley Inn", "narrative" => @blurb <> "\n\nYou push the door open."}

      _kind, _user, _system ->
        :default
    end)

    {:ok, session} = GameSessions.create_session(%{name: "One place", adventure_id: "tin_valley"})
    {:ok, _} = Store.add_memory(Store.get_by_slug(session.id, "innkeep"), memory())
    %{session: session}
  end

  test "the GM prompt of turn 3 has each fact one time", %{session: session} do
    prompt = last_prompt(session, ["I order an ale", "I sit by the fire", @line])
    [_opening, per_turn] = String.split(prompt, "## Perceived facts")

    assert count(prompt, @line) == 1
    assert prompt =~ ~s("overall_intent": "#{@line}")
    assert prompt =~ "- I order an ale → none"
    assert count(prompt, @blurb) == 1
    assert count(prompt, "valley_inn") == 1
    assert count(per_turn, "Valley Inn") == 1
    assert count(prompt, "Present: ") == 1
    assert count(prompt, "Brenna Holt (innkeep)") == 1
    assert count(prompt, @memory) == 1
    assert count(prompt, @gm_memory) == 1
    refute prompt =~ "Elsewhere"
    refute prompt =~ "Present NPCs:"
    refute prompt =~ "Current location:"
    refute prompt =~ "## NPC Memories"
  end

  test "an earlier turn with the same words keeps its outcome", %{session: session} do
    prompt = last_prompt(session, ["I order an ale", @line, @line])

    assert count(prompt, "- #{@line} → none") == 1
    assert prompt =~ ~s("overall_intent": "#{@line}")
  end

  defp memory, do: %{kind: "memory", text: @memory, about: ["valley_inn"]}

  defp last_prompt(session, lines) do
    Enum.reduce(lines, nil, fn line, _prompt ->
      assert {:ok, _} = GameSessions.submit_message(session.id, line)
      assert_received {:gm_prompt, prompt}
      prompt
    end)
  end

  defp count(text, needle), do: length(String.split(text, needle)) - 1
end
