defmodule TalesForge.AI.GMReasoningTest do
  use TalesForgeWeb.ConnCase, async: false

  import Ecto.Query
  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias Ecto.Adapters.SQL.Sandbox
  alias TalesForge.AI.GMReasoning
  alias TalesForge.AI.Prompt.Assemble
  alias TalesForge.Game.Context
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Processor
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Structs.GMStructuredResponse
  alias TalesForge.Game.Structs.PlayerAction
  alias TalesForge.Repo
  alias TalesForge.World.Perception

  # A key the schema does not ask for: it stays in the raw reply only.
  @aside "Withholding the smuggler's mark."

  @gm_reply %{
    "aside" => @aside,
    "narrative" => "Smoke curls under the low beams. Marta watches you over a chipped mug.",
    "npc_memory_updates" => [],
    "mechanical_resolution" => %{"outcome" => "success"},
    "context_summary" => "- Weary Pilgrim, evening"
  }

  setup do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    :ok
  end

  test "a GM turn stores its raw reply as a hidden event", %{conn: conn} do
    {session, player_action} = session_with_action()
    stub_gm(@gm_reply)

    assert {:ok, %{turn_count: 1}} = Processor.run(session.id, {"look around", player_action})

    turn = Repo.get_by!(Turn, game_session_id: session.id, turn_number: 1)
    assert [event] = GMReasoning.list_for_session(session.id)
    assert %SessionEvent{kind: "gm_reasoning", actor: "gm", player_aware: false} = event
    assert event.payload["gm_reply"] == @gm_reply
    refute Map.has_key?(event.payload, "gm_notes")
    assert event.payload["turn_id"] == turn.id
    assert event.payload["turn_number"] == 1
    refute Map.has_key?(event.payload, "what") or Map.has_key?(event.payload, "text")
    assert event.tick == Sessions.get_session!(session.id).world_state["world_tick"]

    session = Sessions.get_session!(session.id)
    refute turn.narrative =~ "smuggler"
    refute Assemble.format_gm_prompt(Context.build_gm_context(session)) =~ "smuggler"

    refute Enum.any?(
             Perception.visible_world(session)["player_aware_events"],
             &(&1["kind"] == "gm_reasoning")
           )

    System.put_env("LLM_PROVIDER", "mock")
    {:ok, _view, html} = live(log_in_admin(conn), ~p"/play/#{session.id}")
    assert html =~ "Marta watches you"
    refute html =~ "smuggler"
  end

  test "the mock GM stores the raw reply too, in turn order" do
    {:ok, session} = Sessions.create_session(%{name: "Mock Reasoning"})

    assert {:ok, _} = Sessions.submit_message(session.id, "look around the tavern")
    assert {:ok, _} = Sessions.submit_message(session.id, "study the chalked slate")

    assert [first, second] = GMReasoning.list_for_session(session.id)
    assert {first.payload["turn_number"], second.payload["turn_number"]} == {1, 2}
    assert first.payload["gm_reply"]["narrative"] =~ "Mock GM"
  end

  test "the turn completes when the reasoning insert fails" do
    {:ok, session} = Sessions.create_session(%{name: "Reasoning Fails"})

    Repo.query!(
      "ALTER TABLE session_events ADD CONSTRAINT no_gm_reasoning CHECK (kind <> 'gm_reasoning')"
    )

    log =
      capture_log(fn ->
        assert {:ok, _} = Sessions.submit_message(session.id, "look around the tavern")
      end)

    assert log =~ "gm reasoning not stored session=#{session.id}"
    assert Repo.get_by(Turn, game_session_id: session.id, turn_number: 1)
    assert GMReasoning.list_for_session(session.id) == []
  end

  test "a failed reasoning insert does not abort a real (non-sandbox) turn transaction" do
    # The sandbox runs each query under a savepoint, which hides aborted
    # transactions; unboxed_run uses a real one, as in production.
    {result, log} =
      with_log(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          session = Repo.insert!(%GameSession{name: "unboxed reasoning", world_state: %{}})

          try do
            turn = %Turn{id: Ecto.UUID.generate(), turn_number: 1}
            gm = GMStructuredResponse.decode(%{"narrative" => "n"})

            {:ok, changes} =
              Ecto.Multi.new()
              |> Ecto.Multi.put(:turn, turn)
              |> GMReasoning.multi_insert(
                %GMReasoning.At{session_id: Ecto.UUID.generate(), tick: 1},
                gm
              )
              |> Ecto.Multi.insert(:after, %SessionEvent{
                game_session_id: session.id,
                kind: "after",
                tick: 2
              })
              |> Repo.transaction()

            {changes, Repo.all(from e in SessionEvent, where: e.game_session_id == ^session.id)}
          after
            Repo.delete!(session)
          end
        end)
      end)

    assert {%{gm_reasoning: nil, after: %SessionEvent{}}, [%SessionEvent{kind: "after"}]} = result
    assert log =~ "gm reasoning not stored"
  end

  test "perception loads only player-aware events from the database" do
    {:ok, session} = Sessions.create_session(%{name: "Perception SQL"})

    Repo.insert!(%SessionEvent{
      game_session_id: session.id,
      kind: "gm_reasoning",
      player_aware: false,
      tick: 1,
      payload: %{"gm_reply" => %{"narrative" => "hidden"}}
    })

    handler = "perception-sql-#{inspect(self())}"
    test_pid = self()

    :telemetry.attach(
      handler,
      Repo.config()[:telemetry_prefix] ++ [:query],
      fn _event, _measurements, %{query: sql}, _ -> send(test_pid, {:sql, sql}) end,
      nil
    )

    visible = Perception.visible_world(Sessions.get_session!(session.id))
    :telemetry.detach(handler)

    refute Enum.any?(visible["player_aware_events"], &(&1["kind"] == "gm_reasoning"))
    assert_received {:sql, sql} when is_binary(sql)
    events_sql = collect_sql([sql]) |> Enum.find(&(&1 =~ ~s(FROM "session_events")))
    assert [_select, where] = String.split(events_sql, "WHERE", parts: 2)
    assert where =~ ~s("player_aware")
  end

  defp collect_sql(acc) do
    receive do
      {:sql, sql} -> collect_sql([sql | acc])
    after
      0 -> acc
    end
  end

  defp stub_gm(reply) do
    Req.Test.stub(TalesForge.AI.LLM, fn conn ->
      Req.Test.json(conn, %{
        "choices" => [%{"message" => %{"role" => "assistant", "content" => Jason.encode!(reply)}}],
        "usage" => %{"prompt_tokens" => 8600, "completion_tokens" => 330}
      })
    end)
  end

  defp session_with_action do
    {:ok, session} = Sessions.create_session(%{name: "GM Reasoning"})
    context = Context.build_intent_context(session)

    player_action =
      "look around the tavern"
      |> Intent.heuristic_intent(context)
      |> Intent.validate_player_action(context)
      |> PlayerAction.encode()

    System.put_env("LLM_PROVIDER", "xai")
    System.put_env("XAI_API_KEY", "test-key")
    {session, player_action}
  end
end
