defmodule TalesForge.Game.Checks.NarrationGuard.Step do
  @moduledoc """
  The narration guard as the GM stage runs it (#833, #1309).
  """

  require Logger

  alias TalesForge.Game.Checks.NarrationGuard
  alias TalesForge.Game.Checks.NarrationGuard.Facts
  alias TalesForge.Game.Chronicle.TurnFacts
  alias TalesForge.Game.Turn.State

  @spec guarded?(State.t()) :: boolean()
  def guarded?(%State{} = turn) do
    NarrationGuard.applies?(turn.intent.clarify, record(turn)) or
      NarrationGuard.Trade.of(turn) != nil or
      (Facts.character?(turn) and not TurnFacts.changed?(turn, TurnFacts.of(turn)))
  end

  @spec narrate(State.t(), ((term() -> term()) -> term())) :: State.t()
  def narrate(%State{adapters: adapters, session: session} = turn, call) do
    if guarded?(turn) do
      ref = make_ref()
      me = self()
      narration = call.(fn _chunk -> send(me, {ref, :streamed}) end)
      check(%{turn | narration: narration, gm_streamed: streamed?(ref, false)})
    else
      failed(%{turn | narration: call.(&adapters.stream.(session.id, &1))})
    end
  end

  defp streamed?(ref, seen) do
    receive do
      {^ref, :streamed} -> streamed?(ref, true)
    after
      0 -> seen
    end
  end

  defp check(%State{narration: {:ok, _}} = turn) do
    turn = guarded_check(turn)
    if turn.gm_streamed, do: release(turn)
    turn
  end

  defp check(%State{} = turn), do: failed(turn)

  defp failed(%State{narration: {:error, reason}} = turn), do: State.halt(turn, {:failed, reason})
  defp failed(turn), do: turn

  defp guarded_check(%State{narration: {:ok, gm_result}} = turn) do
    facts = turn |> Facts.facts() |> NarrationGuard.Trade.put(turn)

    case NarrationGuard.check(gm_result.narrative, facts) do
      [] ->
        turn

      found ->
        Logger.warning(
          "narration replaced session=#{turn.session.id} turn=#{turn.number} " <>
            "found=#{inspect(Enum.map(found, &{&1.kind, &1.detail}))}"
        )

        line = NarrationGuard.replacement(facts)
        turn = %{turn | narration: {:ok, %{gm_result | narrative: line}}}
        put_event(%{turn | gm_text: gm_result.narrative}, found)
    end
  end

  defp release(%State{adapters: adapters, session: session, narration: {:ok, gm_result}}),
    do: adapters.stream.(session.id, {:text, gm_result.narrative})

  defp record(%State{outcome: %{board: board}}), do: Map.get(board, :outcome)
  defp record(%State{}), do: nil

  defp put_event(%State{outcome: %{board: board} = outcome} = turn, found) do
    world = board.world

    event = %{
      "kind" => "turn.narration_replaced",
      "actor" => "server",
      "player_aware" => false,
      "tick" => world["world_tick"] || 0,
      "location_id" => world["location_id"],
      "payload" => %{
        "turn" => turn.number,
        "found" => Enum.map(found, &%{"kind" => Atom.to_string(&1.kind), "detail" => &1.detail})
      }
    }

    %{turn | outcome: %{outcome | board: %{board | events: board.events ++ [event]}}}
  end
end
