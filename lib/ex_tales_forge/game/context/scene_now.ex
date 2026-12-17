defmodule TalesForge.Game.Context.SceneNow do
  @moduledoc """
  The "Scene now" section of the GM prompt: where the character is and who
  is with them, plus the move when this turn changed the location
  (`context[:moved_from]`, set by the turn). The GM narrates from this
  place and voices only the people present, so it can't answer Osric as
  Brenna after the character has left the inn.

  A person that the character knows by name is given by name and id. A
  person that the character does not know by name (`context[:strangers]`,
  by slug, #1023) is given by appearance and a neutral handle, never by a
  name or an id that spells it.
  """

  alias TalesForge.Game.NarratedArrival
  alias TalesForge.Game.Rules.Arrivals

  @doc "The section text."
  @spec section(map()) :: String.t() | nil
  def section(context) do
    world = context.world_state || %{}
    intent = context.intent_context
    here = intent["location_name"] || intent["location_id"]
    people = names(intent, Map.get(context, :strangers, %{}))

    [
      "## Scene now",
      "Where: #{here} (#{intent["location_id"]}).",
      "Present: #{present(intent["present_npcs"], people)}.",
      NarratedArrival.line(world, Map.get(context, :moved_from), here),
      Arrivals.line(Map.get(context, :arrived), people),
      "Narrate from this place. Only the people present can speak or act here; anyone else is elsewhere."
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.map_join(&(&1 <> "\n"))
  end

  defp present([], _people), do: "nobody you need to voice"
  defp present(ids, people), do: Enum.map_join(ids, ", ", &people[&1])

  # How the GM names each present person, by slug.
  defp names(intent, strangers) do
    Map.new(intent["present_npcs"] || [], fn id ->
      case strangers[id] do
        nil -> {id, "#{get_in(intent, ["npc_details", id, "name"]) || id} (#{id})"}
        stranger -> {id, "#{stranger["appearance"]} (#{stranger["handle"]})"}
      end
    end)
  end
end
