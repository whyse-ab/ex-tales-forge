defmodule TalesForge.Game.CharacterVoice.MindStep do
  @moduledoc """
  Connects a turn to `TalesForge.Characters.Mind` (#1231, decision 0116):
  computes the character's mind step before `CharacterVoice` runs.
  """

  alias TalesForge.Characters.Mind
  alias TalesForge.Game.CharacterVoice.PostureFacts
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Turn.State

  @doc """
  Computes the Mind step for the addressed NPC (or a direct speak target
  present at the place) without writing to the database.
  """
  @spec for_turn(State.t(), map() | nil, String.t() | nil) :: map() | nil
  def for_turn(%State{session: session} = turn, ask, npc) when is_binary(npc) do
    run_mind(session.id, npc, build_move(turn, ask, npc))
  end

  def for_turn(
        %State{
          session: session,
          outcome: %{handler: %{handler: "speak", target: target}, board: %{world: world}}
        } = turn,
        _ask,
        nil
      )
      when is_binary(target) do
    if target in Map.get(world, "present_npcs", []) do
      run_mind(session.id, target, build_move(turn, %{words: turn.raw_action}, target))
    end
  end

  def for_turn(_turn, _ask, nil), do: nil

  defp build_move(%State{session: session} = turn, ask, npc) do
    rows = State.rows(turn)
    me = Session.id(session.id, npc) || npc
    player = Cast.player(session.id)

    PostureFacts.of(session.id, rows, {me, player})
    |> Map.put(:command, command(ask))
    |> Map.put(:turn_number, turn.number)
  end

  defp run_mind(session_id, npc, move) do
    case Mind.compute(session_id, npc, move) do
      {deltas, strategy} -> %{npc: npc, deltas: deltas, strategy: strategy}
      nil -> nil
    end
  end

  defp command(%{hook: hook}) when is_binary(hook), do: :ask
  defp command(%{words: words}) when is_binary(words), do: :say
  defp command(_ask), do: nil
end
