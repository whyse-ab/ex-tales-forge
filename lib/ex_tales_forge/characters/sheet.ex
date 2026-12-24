defmodule TalesForge.Characters.Sheet do
  @moduledoc """
  The static sheet of one character in its CharacterVoice prompt (decision 0068,
  decision 0116). The sheet holds only this character's own static identity and
  private notes: its name, looks, OCEAN traits, default Maslow level and
  concerns, backstory, secret, tells, when-pressed ladder, inventory (carried
  items and items for sale, #1138), hooks, memories (secret memories too) and
  whether it has met the character.

  Dynamic mood, trust, posture, stance and strategy live at the tail of the
  CharacterVoice prompt (`TalesForge.Characters.Mind.tail/1`), right before
  the `This turn` section, so this prefix stays byte-identical between turns.
  """

  alias TalesForge.Characters.Cast.FirstMeeting
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Mind
  alias TalesForge.Characters.People
  alias TalesForge.Characters.Person
  alias TalesForge.Characters.Roster.Block

  @drop_keys ~w(personality_traits allowed_moves mood relationship concern_focus)

  @doc """
  The static sheet of the NPC `npc_id` as prompt text, or nil when the session
  has no such NPC. `opts`: `:character` (the character's name), `:stock` and
  `:hooks` (as in `TalesForge.Characters.Roster.Block.of/3`), and
  `:inventory`, the items that the character carries (as in `Block.of/3`).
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
    |> Map.drop(@drop_keys)
    |> Map.merge(Mind.static_fields(inst.personality))
    |> Map.merge(%{
      "memories" => Enum.map(memories(inst), &Map.take(&1, ~w(summary felt secret))),
      "meeting" => to_string(meeting[inst.npc_id])
    })
  end

  defp carried(items), do: Enum.map(List.wrap(items), &Map.take(&1, [:name, :quantity]))

  defp memories(%Person{runtime_state: runtime}), do: runtime["memories"] || []
end
