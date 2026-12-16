defmodule TalesForge.Game.OutcomeRecordReplayTest do
  @moduledoc """
  The outcome record (turn pipeline PR 1, ex-tales-forge
  `docs/design-turn-pipeline.md` §8): the GM prompt has no record, and the
  turn has its `turn.outcome` event (card A1b, #936). `PremiseFirstReplayTest`
  plays the same fixtures with the premise check first.
  """
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Game.Turn
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @fixtures Path.expand("../../fixtures/turn_replay", __DIR__)
  @heading "## Outcome record (booked by the server)"

  setup do
    on_exit(fn ->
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

  describe "the outcome record" do
    test "the GM prompt has no outcome record, and the turn has its turn.outcome event" do
      fixture = fixture("issue_180.json")
      step = Enum.find(fixture["cases"], &(&1["id"] == "h-fp14-sell"))
      session = session(fixture["adventure_id"], fixture["start"])

      assert {:ok, _} = Turn.run(session.id, {step["text"], step["player_action"]})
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
