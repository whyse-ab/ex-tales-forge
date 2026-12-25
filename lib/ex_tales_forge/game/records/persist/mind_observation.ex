defmodule TalesForge.Game.Records.Persist.MindObservation do
  @moduledoc """
  Persists the mind deltas and books a one-line player dossier observation
  memory in the turn's transaction when a character's trust shifts sharply
  (#1238, decision 0116).
  """

  alias TalesForge.Characters
  alias TalesForge.Game.CharacterVoice.MindStep.Interjection
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Memories
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Rules.Mechanics
  alias TalesForge.Game.Schemas.SessionEvent

  @doc "Applies mind deltas and books any dossier observation inside the turn transaction."
  @spec apply_step(Ecto.Repo.t(), map(), map()) :: {:ok, :ok | :skipped | :none}
  def apply_step(repo, game, %{world: world, number: number, ctx: ctx}) do
    case Map.get(ctx, :mind_step) do
      %{character_id: character_id, deltas: deltas} ->
        if game.status == "dead" or Mechanics.dead?(world) do
          {:ok, :skipped}
        else
          :ok = Characters.apply_mind_deltas(game.id, character_id, deltas)
          :ok = Interjection.record(repo, game, %{ctx: ctx})
          book(repo, game.id, %{character_id: character_id, deltas: deltas, number: number})
          {:ok, :ok}
        end

      _none ->
        {:ok, :none}
    end
  end

  defp book(repo, game_id, %{character_id: character_id, deltas: deltas, number: number}) do
    turn_number = deltas.turn_number || number

    if is_integer(turn_number) do
      rows = Chronicle.load(game_id)
      me = Session.id(game_id, character_id) || character_id
      name = Facts.name(rows, me)

      case Characters.mind_observation(deltas, name) do
        text when is_binary(text) ->
          insert_rows(repo, rows, %{
            game_id: game_id,
            character_id: character_id,
            name: name,
            turn_number: turn_number,
            text: text
          })

        nil ->
          :ok
      end
    end

    :ok
  end

  defp insert_rows(repo, rows, %{game_id: game_id, turn_number: turn_number} = info) do
    ids = %{game_session_id: game_id, turn_number: turn_number}

    rows
    |> Memories.mind(info)
    |> Enum.each(fn row ->
      %SessionEvent{player_aware: false}
      |> SessionEvent.changeset(Map.merge(row, ids))
      |> repo.insert!()
    end)
  end
end
