defmodule TalesForge.Game.NarrationGuardTurnTest do
  @moduledoc """
  #833: on a clarify turn the GM stream is buffered, a flagged narration is
  replaced in the stored turn and in the player entries, the player-facing
  stream never carries the replaced text, and the replacement is logged and
  stored as a `turn.narration_replaced` event.
  """
  use TalesForge.DataCase, async: false

  import Ecto.Query
  import ExUnit.CaptureLog
  import TalesForge.PlaytestHelpers, only: [stub_llm: 1]

  alias TalesForge.Characters.Roster
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Turn
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn, as: TurnRow
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  @fixture Path.expand("../../fixtures/turn_replay/gavin_c99e15c0.json", __DIR__)

  @gavin2 ~s(Brenna smiles. "Both the ale and the stew? I could do bread and cheese instead, if you'd rather.")

  setup do
    on_exit(fn ->
      System.put_env("LLM_PROVIDER", "mock")
      System.delete_env("XAI_API_KEY")
    end)

    fixture = @fixture |> File.read!() |> Jason.decode!()
    %{fixture: fixture, session: session(fixture)}
  end

  test "Gavin turn 2: the flagged narration is replaced, and the stream never carries it", %{
    fixture: fixture,
    session: session
  } do
    [t2 | _] = fixture["turns"]
    stub_llm(gm(@gavin2))
    me = self()

    adapters = %Effects{
      gm: fn %{opts: opts} = gm ->
        # The GM streams its text in two chunks, as the streaming client does.
        opts[:on_text].({:text, "Brenna smiles."})
        opts[:on_text].({:text, @gavin2})
        TalesForge.AI.LLM.complete_turn(gm)
      end,
      stream: fn _id, chunk -> send(me, {:stream, chunk}) end
    }

    log =
      capture_log(fn ->
        assert {:ok, payload} =
                 Turn.run(session.id, {t2["text"], t2["player_action"]}, adapters: adapters)

        send(me, {:payload, payload})
      end)

    assert_received {:payload, payload}
    gm_entry = Enum.find(payload.entries, &(&1.role == "gm"))
    line = ~s(Brenna Holt asks, "The ale for 2 copper, or the bowl of stew for 5 copper?")
    assert gm_entry.text == line

    stored = Repo.one!(from(t in TurnRow, where: t.game_session_id == ^session.id, select: t))
    assert stored.narrative == line

    streamed = collect_stream()
    assert streamed == [{:text, line}]
    refute Enum.any?(streamed, fn {:text, text} -> text =~ "bread" end)

    assert log =~ "narration replaced session=#{session.id} turn=#{stored.turn_number}"
    assert log =~ "bread and cheese"

    assert [%{"turn" => turn, "found" => found}] =
             Repo.all(
               from(e in SessionEvent,
                 where: e.game_session_id == ^session.id and e.kind == "turn.narration_replaced",
                 select: e.payload
               )
             )

    assert turn == stored.turn_number
    assert %{"kind" => "goods", "detail" => "bread and cheese"} in found
  end

  test "a clarify narration that only asks is kept, and streams once after the check", %{
    fixture: fixture,
    session: session
  } do
    [t2 | _] = fixture["turns"]
    text = ~s(Brenna looks up. "Both the ale and the stew?")
    stub_llm(gm(text))
    me = self()

    adapters = %Effects{
      gm: fn %{opts: opts} = gm ->
        opts[:on_text].({:text, text})
        TalesForge.AI.LLM.complete_turn(gm)
      end,
      stream: fn _id, chunk -> send(me, {:stream, chunk}) end
    }

    assert {:ok, payload} =
             Turn.run(session.id, {t2["text"], t2["player_action"]}, adapters: adapters)

    assert Enum.find(payload.entries, &(&1.role == "gm")).text == text
    assert collect_stream() == [{:text, text}]
  end

  defp collect_stream(acc \\ []) do
    receive do
      {:stream, chunk} -> collect_stream([chunk | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp gm(narrative) do
    fn
      :gm, _user, _system ->
        %{"narrative" => narrative, "context_summary" => "", "npc_memory_updates" => []}

      _kind, _user, _system ->
        :default
    end
  end

  defp session(fixture) do
    {:ok, created} =
      Sessions.create_session(%{name: "Gavin guard", adventure_id: fixture["adventure_id"]})

    session = Sessions.get_session!(created.id)
    character = Map.put(session.world_state["character"], "location_id", fixture["location_id"])

    world =
      Map.merge(session.world_state, %{
        "character" => character,
        "location_id" => fixture["location_id"]
      })

    session = session |> GameSession.changeset(%{world_state: world}) |> save_session!()

    # Brenna's stock is on the fact ledger (#920).
    %{"innkeep" => brenna} = Roster.traders(session.id, ["innkeep"])
    reset_ledger!(session.id, %{brenna.id => %{"inventory" => fixture["brenna_stock"]}})
    session
  end
end
