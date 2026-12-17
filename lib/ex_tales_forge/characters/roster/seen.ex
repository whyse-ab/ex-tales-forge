defmodule TalesForge.Characters.Roster.Seen do
  @moduledoc """
  The present people of the GM prompt as the player character sees them
  (#1029, decision 0069). The GM narrator gets only what the character
  knows and observes:

    * a person the character knows (a `knows` fact, decision 0065) has the
      slug as `"id"`, the name and the appearance;
    * a stranger has the neutral handle as `"id"` and the appearance.

  A block has no psyche, mood, stock, hooks, secrets or memories. The mind
  of an NPC goes only to its own NPC Actor call (decision 0068).
  """

  alias TalesForge.Characters.Person

  @doc """
  The block of each present person, in order. `strangers` are the people
  that the character does not know by name, by slug
  (`TalesForge.Game.Chronicle.Strangers.of/1`). `ask` is the `/ask` of the
  turn: when the engine refused it, the block of that NPC gets `"asked"`.
  """
  @spec blocks([Person.t()], %{String.t() => map()}, map() | nil) :: [map()]
  def blocks(people, strangers, ask),
    do: Enum.map(people, &(&1 |> block(strangers[&1.npc_id]) |> put_asked(&1.npc_id, ask)))

  defp block(%Person{npc_id: slug, personality: definition}, nil) do
    %{
      "id" => slug,
      "name" => Map.get(definition, "name", slug),
      "appearance" => definition["appearance"]
    }
  end

  defp block(%Person{personality: definition}, stranger) do
    %{
      "id" => stranger["handle"],
      "appearance" => stranger["appearance"] || definition["appearance"]
    }
  end

  # The character asked this NPC about a lead that the NPC does not know:
  # the NPC says so, briefly.
  defp put_asked(block, slug, %{refused: reason, npc: slug}) when is_binary(reason),
    do:
      Map.put(
        block,
        "asked",
        "The character asked this person about a lead that this person does not know (#{reason}). " <>
          "This person says so, briefly."
      )

  defp put_asked(block, _slug, _ask), do: block
end
