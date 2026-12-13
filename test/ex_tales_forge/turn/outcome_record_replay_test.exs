defmodule TalesForge.Turn.OutcomeRecordReplayTest do
  @moduledoc """
  The outcome record with `TURN_OUTCOME_IN_PROMPT=off` (turn pipeline PR 1,
  ex-tales-forge `docs/design-turn-pipeline.md` §8): the GM prompt has no
  record. The turn still has its `turn.outcome` event, because recording has no
  flag (card A1b). The turns with the flag on
  are in `PremiseFirstReplayTest` (the same fixtures, now played with the
  premise check first).
  """
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Turn.Processor
  alias TalesForge.Turn.Sessions
  alias TalesForge.Repo
  alias TalesForge.Turn.Schemas.GameSession
  alias TalesForge.Turn.Schemas.SessionEvent

  @fixtures Path.expand("../../fixtures/turn_replay", __DIR__)
  @heading "## Outcome record (booked by the server)"
  @env ~w(TURN_OUTCOME_IN_PROMPT)

  setup do
    saved = Map.new(@env, &{&1, System.get_env(&1)})

    on_exit(fn ->
      Enum.each(saved, fn
        {key, nil} -> System.delete_env(key)
        {key, value} -> System.put_env(key, value)
      end)

      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    test_pid = self()

    stub_llm(fn
      :gm, user, _system ->
        send(test_pid, {:gm_prompt, user})
        %{"narrative" => "The table waits."}

      _kind, _user, _system ->
        :default
    end)

    System.put_env("TURN_OUTCOME_IN_PROMPT", "on")
    :ok
  end

  defp fixture(name), do: @fixtures |> Path.join(name) |> File.read!() |> Jason.decode!()

  defp session(adventure_id, start) do
    {:ok, session} = Sessions.create_session(%{name: "Replay", adventure_id: adventure_id})
    session = Sessions.get_session!(session.id)

    character =
      session.world_state["character"]
      |> Map.put("coins", start["coins"])
      |> Map.put("inventory", start["inventory"])

    world = Map.put(session.world_state, "character", character)
    session |> GameSession.changeset(%{world_state: world}) |> save_session!()
  end

  describe "TURN_OUTCOME_IN_PROMPT off" do
    test "the GM prompt has no outcome record, and the turn still has its turn.outcome event" do
      System.put_env("TURN_OUTCOME_IN_PROMPT", "off")
      fixture = fixture("issue_180.json")
      step = Enum.find(fixture["cases"], &(&1["id"] == "h-fp14-sell"))
      session = session(fixture["adventure_id"], fixture["start"])

      assert {:ok, _} = Processor.run(session.id, {step["text"], step["player_action"]})
      assert_received {:gm_prompt, prompt}
      refute prompt =~ @heading

      assert Repo.exists?(
               from(e in SessionEvent,
                 where: e.game_session_id == ^session.id and e.kind == "turn.outcome"
               )
             )
    end
  end
end
