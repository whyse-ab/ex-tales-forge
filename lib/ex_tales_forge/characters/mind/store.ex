defmodule TalesForge.Characters.Mind.Store do
  @moduledoc """
  Persistence edge for `TalesForge.Characters.Mind` (#1231, decision 0116).

  Reads a character's persisted state before calling pure `Mind.step/2`, and
  writes the resulting deltas back to `character_memories` and `characters`
  idempotently per turn number.
  """

  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Mind
  alias TalesForge.Characters.People
  alias TalesForge.Characters.Person

  @doc """
  Reads the character's persisted state and computes `Mind.step/2` without
  writing to the database. Returns `nil` when the game has no such character.
  """
  @spec compute(Ecto.UUID.t(), String.t(), Mind.move()) :: {Mind.deltas(), String.t()} | nil
  def compute(game_id, character_id, move) when is_binary(character_id) and is_map(move) do
    case People.get(game_id, character_id) do
      %Person{} = character ->
        player_id = Relationships.player_id(game_id)

        state = %{
          definition: character.personality,
          trust: Relationships.score(character.row.id, player_id),
          player_cha: Relationships.character_cha(player_id),
          mood: character.runtime_state["mood"],
          runtime: character.runtime_state,
          turn_number: move[:turn_number]
        }

        Mind.step(state, move)

      nil ->
        nil
    end
  end

  @doc """
  Persists the deltas from `Mind.step/2` onto the character's relationship fact,
  `characters.mood` and `characters.runtime`. Idempotent per turn number.
  """
  @spec apply_deltas(Ecto.UUID.t(), String.t(), Mind.deltas()) :: :ok
  def apply_deltas(_game_id, _character_id, %{changed?: false}), do: :ok

  def apply_deltas(game_id, character_id, %{changed?: true} = deltas)
      when is_binary(character_id) do
    case People.get(game_id, character_id) do
      %Person{} = character ->
        if already_applied?(character.runtime_state, deltas.turn_number) do
          :ok
        else
          persist_character({game_id, character_id}, character, deltas)
        end

      nil ->
        :ok
    end
  end

  defp already_applied?(runtime, turn_number) when is_integer(turn_number),
    do: runtime["mind_turn"] == turn_number

  defp already_applied?(_runtime, _turn_number), do: false

  defp persist_character({game_id, character_id}, character, deltas) do
    {:ok, _score} = Relationships.put(game_id, character_id, Mind.clamp_trust(deltas.trust))

    runtime =
      character.runtime_state
      |> Map.put("mood", deltas.mood)
      |> Map.put("posture", deltas.posture_id)
      |> Map.put("strategy", deltas.strategy)
      |> Map.put("mind_pressure", deltas.pressure)
      |> maybe_put_turn(deltas.turn_number)

    _updated = People.update!(character, runtime)
    :ok
  end

  defp maybe_put_turn(runtime, turn_number) when is_integer(turn_number),
    do: Map.put(runtime, "mind_turn", turn_number)

  defp maybe_put_turn(runtime, _turn_number), do: runtime
end
