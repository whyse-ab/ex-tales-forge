defmodule TalesForge.Game.CharacterVoice.MindStep do
  @moduledoc """
  Connects a turn to `TalesForge.Characters.Mind` (#1231, #1235, decision 0116):
  computes the character's mind step before `CharacterVoice` runs.

  On an addressed turn it also reads the character's gut reaction to the
  player's words (`TalesForge.Game.CharacterVoice.MindStep.GutReaction`)
  and passes the tag as `:gut`. Ambient turns make no such call.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.CharacterVoice.MindStep.GutReaction
  alias TalesForge.Game.Turn.State

  @doc """
  Computes the Mind step for the addressed character (or a direct speak target
  present at the place) without writing to the database.
  """
  @spec for_turn(State.t(), map() | nil, String.t() | nil) :: map() | nil
  def for_turn(%State{} = turn, ask, character_id) when is_binary(character_id) do
    addressed(turn, ask, character_id)
  end

  def for_turn(%State{outcome: outcome} = turn, _ask, nil) do
    case speak_target(outcome) do
      target when is_binary(target) -> addressed(turn, %{words: turn.raw_action}, target)
      nil -> nil
    end
  end

  # The direct speak target when it is present at the place, else nil.
  defp speak_target(%{handler: %{handler: "speak", target: target}, board: %{world: world}})
       when is_binary(target) do
    if target in Map.get(world, "present_npcs", []), do: target
  end

  defp speak_target(_outcome), do: nil

  defp addressed(%State{session: game} = turn, ask, character_id) do
    move =
      turn
      |> GutReaction.move(ask, character_id)
      |> GutReaction.put_gut({turn, ask, character_id})

    case Characters.compute_mind(game.id, character_id, move) do
      {deltas, strategy} ->
        %{
          character_id: character_id,
          deltas: deltas,
          strategy: strategy,
          gut: move[:gut],
          gut_reason: move[:gut_reason]
        }

      nil ->
        nil
    end
  end
end
