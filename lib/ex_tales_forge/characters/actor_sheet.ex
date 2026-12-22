defmodule TalesForge.Characters.ActorSheet do
  @moduledoc """
  The sheet of one NPC in its NPC Actor prompt (decision 0068). The sheet has
  only this NPC's own mind: its name, looks, OCEAN traits, Maslow level,
  mood, concerns, inventory (the carried items and the items for sale, #1138), hooks, memories (secret memories too)
  and whether it has met the character. It has nothing of another person.
  """

  alias TalesForge.Characters.Cast.FirstMeeting
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.People
  alias TalesForge.Characters.Person
  alias TalesForge.Characters.Roster.NpcBlock

  @doc """
  The sheet of the NPC `npc_id` as prompt text, or nil when the session has
  no such NPC. `opts`: `:character` (the character's name), `:stock` and
  `:hooks` (as in `TalesForge.Characters.Roster.NpcBlock.of/3`), and
  `:inventory`, the items that the character carries (as in `NpcBlock.of/3`).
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
    |> NpcBlock.of(score, Keyword.update(opts, :inventory, [], &carried/1))
    |> Map.drop(["personality_traits", "allowed_moves"])
    |> Map.merge(psyche(inst.personality))
    |> Map.merge(%{
      "memories" => Enum.map(memories(inst), &Map.take(&1, ~w(summary felt secret))),
      "meeting" => to_string(meeting[inst.npc_id])
    })
  end

  defp carried(items), do: Enum.map(List.wrap(items), &Map.take(&1, [:name, :quantity]))

  # OCEAN, the Maslow level and the concerns of the definition.
  defp psyche(definition) do
    %{
      "ocean" => definition["ocean"] || get_in(definition, ["motivations", "personality_traits"]),
      "maslow" => definition["maslow"],
      "concerns" => Enum.map(List.wrap(definition["concerns"]), & &1["text"])
    }
  end

  defp memories(%Person{runtime_state: runtime}), do: runtime["memories"] || []
end
