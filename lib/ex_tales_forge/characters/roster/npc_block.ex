defmodule TalesForge.Characters.Roster.NpcBlock do
  @moduledoc """
  The prompt block of one NPC: its definition and its runtime state, merged.
  The GM prompt has one block for each present NPC
  (`TalesForge.Characters.Roster.format_gm_sections/3`). The NPC Actor
  prompt has the block of its one NPC (`TalesForge.Characters.ActorSheet`,
  decision 0068).
  """

  alias TalesForge.Characters.Person
  alias TalesForge.Characters.Roster.Hooks

  @doc """
  The block of the NPC `inst`, with `score`, its relationship to the
  character. `opts`: `:stock`, the stock on the chronicle of each NPC by slug
  (#920), and `:hooks`, the chronicle view of the hooks and allowed moves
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
      "stock" => visible_stock(opts |> Keyword.get(:stock, %{}) |> Map.get(inst.npc_id, [])),
      "concern_focus" => concern["focus"]
    }
    |> Hooks.put(definition["hooks"], nil)
    |> Hooks.put(definition["hooks"], opts[:hooks])
  end

  defp visible_stock(stock) do
    stock
    |> List.wrap()
    |> Enum.map(&Map.take(&1, ["id", "name", "price_copper", "quantity"]))
  end
end
