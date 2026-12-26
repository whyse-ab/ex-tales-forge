defmodule TalesForge.Game.GroundRepliesInSaidTest do
  @moduledoc """
  Issue #1096 (Refs #1079): character voice and GM prompts ground what a
  character "said" in stored replies only, also before the first turn.
  """
  # async: false - uses stub_llm and the intent_jev switch (mutates app env)
  use TalesForge.DataCase, async: false

  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.AdventureIds, as: Ids
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Chronicle.TalkStub
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Sessions

  @grounding_voice "These replies are everything you have said to the character so far."
  @grounding_voice_empty "You have said nothing to the character yet."
  @grounding_gm "These replies are everything the character has said to the player so far."
  @grounding_gm_empty "No turns have been told yet."

  setup do
    mode = Application.get_env(:ex_tales_forge, :intent_jev)
    {:ok, session} = Sessions.create_session(%{name: "Ground said", adventure_id: "tin_valley"})
    id = session.id
    _ = Chronicle.run(id, :start)
    TalkStub.put(:pid, self())

    on_exit(fn ->
      if mode,
        do: Application.put_env(:ex_tales_forge, :intent_jev, mode),
        else: Application.delete_env(:ex_tales_forge, :intent_jev)

      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
      if pid = Instance.whereis(id), do: GenServer.stop(pid)
    end)

    Application.put_env(:ex_tales_forge, :intent_jev, :off)

    rows = Chronicle.load(id)
    listener_slug = Ids.keeper_id()
    listener_id = Session.id(id, listener_slug)
    listener_name = Ids.character(listener_slug)["name"]
    leads = Hooks.known(rows, listener_id)
    assert leads != []

    %{
      id: id,
      listener_name: listener_name
    }
  end

  defp last_turn(id) do
    Sessions.get_session!(id)
    |> Repo.preload(:turns)
    |> Map.get(:turns)
    |> Enum.max_by(& &1.turn_number)
  end

  test "talk turn with nothing named yet grounds the reply in stored talk", %{
    id: id,
    listener_name: name
  } do
    test_pid = self()
    first_line = "What is the local news around here?"
    second_line = "Tell me more about the first person you just mentioned."

    TalkStub.put(:reads, %{
      first_line => "/say #{first_line} to #{name}",
      second_line => "/say #{second_line} to #{name}"
    })

    stub_llm(fn
      :character_voice, user, _system ->
        send(test_pid, {:voice_prompt, user})

        reply =
          cond do
            user =~ second_line and user =~ @grounding_voice ->
              ~s("I have not named anyone yet.")

            user =~ second_line ->
              ~s("Osric Vane, down by the square.")

            true ->
              ~s("Quiet week so far. Rain on the road and little else.")
          end

        %{"narrative" => reply}

      _kind, _user, _system ->
        :default
    end)

    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, first_line)
    assert_received {:voice_prompt, _first_prompt}

    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, second_line)
    assert_received {:voice_prompt, second_prompt}

    assert second_prompt =~ @grounding_voice
    assert second_prompt =~ "say you have not named it yet."

    story = last_turn(id).narrative
    assert story =~ "I have not named anyone yet."
    refute story =~ "Osric Vane"
  end

  test "first talk turn to a character carries the short grounding line", %{
    id: id,
    listener_name: name
  } do
    test_pid = self()
    line = "Good evening."

    TalkStub.put(:reads, %{line => "/say #{line} to #{name}"})

    stub_llm(fn
      :character_voice, user, _system ->
        send(test_pid, {:voice_prompt, user})
        %{"narrative" => ~s("Good evening.")}

      _kind, _user, _system ->
        :default
    end)

    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, line)
    assert_received {:voice_prompt, prompt}

    assert prompt =~ @grounding_voice_empty
    assert prompt =~ "say you have not named it yet."
  end

  test "GM turn carries the grounding line in recent exchange, also before the first turn", %{
    id: id
  } do
    test_pid = self()
    first_line = "I study the rafters and listen to the room."
    second_line = "Tell me more about the first person you just mentioned."

    stub_llm(fn
      :gm, user, _system ->
        send(test_pid, {:gm_prompt, user})
        %{"narrative" => "The rafters creak in the draft."}

      _kind, _user, _system ->
        :default
    end)

    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, first_line)
    assert_received {:gm_prompt, first_prompt}

    assert first_prompt =~ "## Recent exchange"
    assert first_prompt =~ @grounding_gm_empty
    assert first_prompt =~ "the character says it has not named it yet."

    assert {:ok, %{status: :processing}} = Sessions.submit_message(id, second_line)
    assert_received {:gm_prompt, second_prompt}

    assert second_prompt =~ "## Recent exchange"

    assert second_prompt =~
             "These replies are told: do not repeat their lines, gestures or phrases."

    assert second_prompt =~ @grounding_gm
    assert second_prompt =~ "the character says it has not named it yet."
  end
end
