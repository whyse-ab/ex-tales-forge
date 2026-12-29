defmodule TalesForge.Characters.Sheet.Static do
  @moduledoc false

  alias TalesForge.Characters.Mind
  alias TalesForge.Characters.Roster.Hooks
  alias TalesForge.World

  @spec build(map(), map()) :: map()
  def build(definition, inventory) when is_map(definition) do
    id = inventory[:id] || definition["id"]

    %{}
    |> Map.merge(Mind.static_fields(definition))
    |> Map.merge(identity(definition, id))
    |> Map.put("inventory", inventory(definition, inventory))
    |> put_hooks(definition["hooks"], inventory[:hooks])
  end

  defp inventory(definition, inventory) do
    carried = Map.get(inventory, :inventory, definition["inventory"])
    offers = Map.get(inventory, :offers, definition["stock"])
    Enum.map(stacks(carried), &carried_item/1) ++ offers_for_sale(offers)
  end

  defp identity(definition, id) do
    definition
    |> Map.take(~w(role appearance personality))
    |> Map.put("id", id)
    |> Map.put("name", Map.get(definition, "name", id))
  end

  defp put_hooks(sheet, definition_hooks, view) do
    sheet
    |> Hooks.put(definition_hooks, nil)
    |> Hooks.put(definition_hooks, view)
    |> Map.delete("allowed_moves")
  end

  defp carried_item(item),
    do: %{"name" => item["name"] || item["id"], "quantity" => item["quantity"]}

  defp offers_for_sale(offers) do
    for item <- stacks(offers), copper = item["price_copper"] do
      item |> carried_item() |> Map.put("id", item["id"]) |> Map.put("price", World.money(copper))
    end
  end

  defp stacks(items) do
    items
    |> List.wrap()
    |> Enum.map(&strings/1)
    |> Enum.map(&Map.put(&1, "quantity", &1["quantity"] || 1))
    |> Enum.filter(&(is_integer(&1["quantity"]) and &1["quantity"] > 0))
  end

  defp strings(item) do
    item = if is_struct(item), do: Map.from_struct(item), else: item
    Map.new(item, fn {k, v} -> {to_string(k), v} end)
  end
end
