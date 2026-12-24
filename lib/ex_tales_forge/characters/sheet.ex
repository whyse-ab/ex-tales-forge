defmodule TalesForge.Characters.Sheet do
  @moduledoc """
  The sheet of one character in its CharacterVoice prompt (decision 0068). The sheet has
  only this character's own mind: its name, looks, OCEAN traits, Maslow level,
  mood, concerns, inventory (the carried items and the items for sale, #1138), hooks, memories (secret memories too)
  and whether it has met the character. It has nothing of another person.
  """

  alias TalesForge.Characters.Cast.FirstMeeting
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.People
  alias TalesForge.Characters.Person
  alias TalesForge.Characters.Postures
  alias TalesForge.Characters.Roster.Block

  @doc """
  The sheet of the NPC `npc_id` as prompt text, or nil when the session has
  no such NPC. `opts`: `:character` (the character's name), `:stock` and
  `:hooks` (as in `TalesForge.Characters.Roster.Block.of/3`), and
  `:inventory`, the items that the character carries (as in `Block.of/3`),
  and `:facts`, the live Chronicle facts of the scene for the posture
  (`TalesForge.Characters.Postures`).
  """
  @spec format(Ecto.UUID.t(), String.t(), keyword()) :: String.t() | nil
  def format(session_id, npc_id, opts) do
    case People.get(session_id, npc_id) do
      %Person{} = inst -> "## You\n" <> Jason.encode!(sheet(session_id, inst, opts), pretty: true)
      nil -> nil
    end
  end

  defp sheet(session_id, %Person{} = inst, opts) do
    score = Relationships.score(inst.row.id, Relationships.player_id(session_id))
    meeting = FirstMeeting.mark([{inst, score}], opts[:character])

    inst
    |> Block.of(score, Keyword.update(opts, :inventory, [], &carried/1))
    |> Map.drop(["personality_traits", "allowed_moves"])
    |> Map.merge(Postures.levers(inst.personality, {opts[:facts], score}))
    |> Map.merge(%{
      "memories" => Enum.map(memories(inst), &Map.take(&1, ~w(summary felt secret))),
      "meeting" => to_string(meeting[inst.npc_id])
    })
  end

  defp carried(items), do: Enum.map(List.wrap(items), &Map.take(&1, [:name, :quantity]))

  defp memories(%Person{runtime_state: runtime}), do: runtime["memories"] || []
end
