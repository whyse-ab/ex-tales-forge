defmodule TalesForge.Game.PromptOnePlaceTest do
  @moduledoc """
  Decision 0009: one place per fact in a prompt. On turn 3, where the player
  repeats the line of turn 2, the GM prompt has the current line, the
  opening text, the place, who is present and each NPC memory one time, and
  no list of the people elsewhere.
  """
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.GameCharacter.Store
  alias TalesForge.GameSessions

  @blurb "A timber inn at the foot of the tin road. Miners drink here. The valley road runs east toward the cut."
  @line "I ask the innkeeper about the road north"
  @memory "The stranger paid for a room in silver."

  setup do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    test_pid = self()

    stub_llm(fn
      :gm, user, system ->
        send(test_pid, {:gm_prompt, "--- system ---\n#{system}\n--- user ---\n#{user}"})
        :default

      :scene, _user, _system ->
        %{"location_name" => "Valley Inn", "narrative" => @blurb <> "\n\nYou push the door open."}

      _kind, _user, _system ->
        :default
    end)

    :ok
  end

  test "the GM prompt of turn 3 has each fact one time" do
    {:ok, session} = GameSessions.create_session(%{name: "One place", adventure_id: "tin_valley"})
    innkeep = Store.get_by_slug(session.id, "innkeep")

    {:ok, _} =
      Store.add_memory(innkeep, %{kind: "memory", text: @memory, about: ["valley_inn"]})

    prompt =
      Enum.reduce(["I order an ale", @line, @line], nil, fn line, _prompt ->
        assert {:ok, _} = GameSessions.submit_message(session.id, line)
        assert_received {:gm_prompt, prompt}
        prompt
      end)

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
    refute prompt =~ "Elsewhere"
    refute prompt =~ "Present NPCs:"
    refute prompt =~ "Current location:"
    refute prompt =~ "## NPC Memories"
  end

  defp count(text, needle), do: length(String.split(text, needle)) - 1
end
