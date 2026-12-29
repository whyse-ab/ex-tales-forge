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
  alias TalesForge.Characters.People
  alias TalesForge.Characters.Person

  @doc """
  The static sheet of the NPC `npc_id` as prompt text, or nil when the session
  has no such NPC. `opts`: `:character` (the character's name), `:stock` and
  `:hooks` (the stock on the chronicle by slug, and the chronicle hook
  view), and `:inventory`, the items that the character carries.
  """
  @spec format(Ecto.UUID.t(), String.t(), keyword()) :: String.t() | nil
  def format(session_id, npc_id, opts) do
    case People.get(session_id, npc_id) do
      %Person{} = inst -> "## You\n" <> Jason.encode!(sheet(session_id, inst, opts), pretty: true)
      nil -> nil
    end
  end

  defp sheet(session_id, %Person{} = inst, opts) do
    {_score, recorded} = Relationships.sheet_scores(session_id, inst.row.id)
    meeting = FirstMeeting.mark([{inst, recorded}], opts[:character])

    inventory = %{
      id: inst.npc_id,
      inventory: Keyword.get(opts, :inventory, []),
      offers: opts |> Keyword.get(:stock, %{}) |> Map.get(inst.npc_id, []),
      hooks: opts[:hooks]
    }

    inst.personality
    |> static(inventory)
    |> Map.merge(%{
      "memories" => Enum.map(memories(inst), &Map.take(&1, ~w(summary felt secret))),
      "meeting" => to_string(meeting[inst.npc_id])
    })
  end

  @spec static(map(), map()) :: map()
  def static(definition, inventory \\ %{}),
    do: TalesForge.Characters.Sheet.Static.build(definition, inventory)

  defp memories(%Person{runtime_state: runtime}), do: runtime["memories"] || []
end
