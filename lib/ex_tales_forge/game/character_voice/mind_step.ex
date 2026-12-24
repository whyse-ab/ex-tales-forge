defmodule TalesForge.Game.CharacterVoice.MindStep do
  @moduledoc """
  Connects a turn to `TalesForge.Characters.Mind` (#1231, decision 0116):
  computes the character's mind step before `CharacterVoice` runs.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.CharacterVoice.PostureFacts
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Turn.State

  @doc """
  Computes the Mind step for the addressed character (or a direct speak target
  present at the place) without writing to the database.
  """
  @spec for_turn(State.t(), map() | nil, String.t() | nil) :: map() | nil
  def for_turn(%State{session: game} = turn, ask, character_id) when is_binary(character_id) do
    run_mind(game.id, character_id, build_move(turn, ask, character_id))
  end

  def for_turn(
        %State{
          session: game,
          outcome: %{handler: %{handler: "speak", target: target}, board: %{world: world}}
        } = turn,
        _ask,
        nil
      )
      when is_binary(target) do
    if target in Map.get(world, "present_npcs", []) do
      run_mind(game.id, target, build_move(turn, %{words: turn.raw_action}, target))
    end
  end

  def for_turn(_turn, _ask, nil), do: nil

  defp build_move(%State{session: game} = turn, ask, character_id) do
    rows = State.rows(turn)
    me = Session.id(game.id, character_id) || character_id
    player = Cast.player(game.id)

    PostureFacts.of(game.id, rows, {me, player})
    |> Map.put(:command, command(ask))
    |> Map.put(:turn_number, turn.number)
  end

  defp run_mind(game_id, character_id, move) do
    case Characters.compute_mind(game_id, character_id, move) do
      {deltas, strategy} -> %{character_id: character_id, deltas: deltas, strategy: strategy}
      nil -> nil
    end
  end

  defp command(%{hook: hook}) when is_binary(hook), do: :ask
  defp command(%{words: words}) when is_binary(words), do: :say
  defp command(_ask), do: nil
end
