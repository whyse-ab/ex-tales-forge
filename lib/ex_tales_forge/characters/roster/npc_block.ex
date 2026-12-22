defmodule TalesForge.Characters.Roster.NpcBlock do
  @moduledoc """
  The prompt block of one NPC: its definition and its runtime state, merged.
  Only the NPC Actor prompt has it, for its one NPC
  (`TalesForge.Characters.ActorSheet`, decision 0068). The GM prompt has the
  people as the character sees them (`TalesForge.Characters.Roster.Seen`).
  """

  alias TalesForge.Characters.Person
  alias TalesForge.Characters.Roster.Hooks
  alias TalesForge.World

  @doc """
  The block of the NPC `inst`, with `score`, its relationship to the
  character. `opts`: `:stock`, the stock on the chronicle of each NPC by slug
  (#920), `:inventory`, the items that the character carries, and `:hooks`, the chronicle view of the hooks and allowed moves
  (#899, `TalesForge.Characters.Roster.Hooks`).
  """
  @spec of(Person.t(), number(), keyword()) :: map()
  def of(%Person{} = inst, score, opts) do
    definition = inst.personality
    runtime = inst.runtime_state
    concern = runtime["current_concern"] || %{}
    motivations = definition["motivations"] || %{}

    %{
      "id" => inst.npc_id,
      "name" => Map.get(definition, "name", inst.npc_id),
      "role" => Map.get(definition, "role"),
      "appearance" => Map.get(definition, "appearance"),
      "personality" => Map.get(definition, "personality"),
      "personality_traits" => motivations["personality_traits"],
      "mood" => runtime["mood"],
      "relationship" => score,
      # One inventory: the carried items, then the goods for sale (#1138).
      "inventory" =>
        List.wrap(opts[:inventory]) ++
          visible_stock(opts |> Keyword.get(:stock, %{}) |> Map.get(inst.npc_id, [])),
      "concern_focus" => concern["focus"]
    }
    |> Hooks.put(definition["hooks"], nil)
    |> Hooks.put(definition["hooks"], opts[:hooks])
  end

  # The GM sees each price in the fewest coins, never raw copper (decision 0081).
  defp visible_stock(stock) do
    for %{"price_copper" => copper} = item <- stock,
        do: item |> Map.take(["id", "name", "quantity"]) |> Map.put("price", World.money(copper))
  end
end
