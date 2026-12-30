defmodule TalesForge.Game.CharacterVoice.MindStep do
  @moduledoc """
  Connects a turn to `TalesForge.Characters.Mind` (#1231, #1235, decision 0116):
  computes the character's mind step before `CharacterVoice` runs.

  On an addressed turn it also reads the character's gut reaction to the
  player's words (`TalesForge.Game.CharacterVoice.MindStep.GutReaction`)
  and passes the tag as `:gut`. Ambient turns make no such call.

  The move also carries the turn's resolved social roll (#1244), so `Mind`
  can react to a win or a loss. A social roll at a present character that
  the turn addresses in no other way counts as an addressed turn for that
  character (`TalesForge.Game.CharacterVoice.MindStep.SocialRoll`).

  When the strategy is `leave`, the mind step also carries the adjacent
  place the character leaves to (`:leave`, #1250,
  `TalesForge.Game.CharacterVoice.MindStep.Leave`).
  """

  alias TalesForge.Characters
  alias TalesForge.Game.CharacterVoice.MindStep.Errand
  alias TalesForge.Game.CharacterVoice.MindStep.GutReaction
  alias TalesForge.Game.CharacterVoice.MindStep.Leave
  alias TalesForge.Game.CharacterVoice.MindStep.SocialRoll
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
    case SocialRoll.target(turn, outcome) do
      target when is_binary(target) -> addressed(turn, %{words: turn.raw_action}, target)
      nil -> nil
    end
  end

  defp addressed(%State{session: game} = turn, ask, character_id) do
    move =
      turn
      |> GutReaction.move(ask, character_id)
      |> GutReaction.put_gut({turn, ask, character_id})
      |> SocialRoll.put(turn)

    case Characters.compute_mind(game.id, character_id, move) do
      {deltas, strategy} ->
        %{
          character_id: character_id,
          deltas: deltas,
          strategy: strategy,
          gut: move[:gut],
          gut_reason: move[:gut_reason]
        }
        |> Leave.put(turn)
        |> Errand.put(turn, ask)

      nil ->
        nil
    end
  end
end
