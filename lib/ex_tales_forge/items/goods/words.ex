defmodule TalesForge.Items.Goods.Words do
  @moduledoc """
  Goods as words and raw maps name them. The item of a list that words
  name: by its id, its readable id ("ale_mug": "ale mug") or its name,
  either way round. Stock and carried items in one shape, a sale, and an
  amount of copper in words. Pure.

      iex> TalesForge.Items.Goods.Words.resolve_item_id("my mug of ale", [%{"id" => "ale_mug", "name" => "Mug of Ale"}])
      "ale_mug"
      iex> TalesForge.Items.Goods.Words.resolve_item_id("boots", [%{"id" => "ale_mug", "name" => "Mug of Ale"}])
      nil
  """

  @doc "The id of the item of `items` the words `hint` name, or nil."
  @spec resolve_item_id(String.t() | nil, [map()]) :: String.t() | nil
  def resolve_item_id(hint, items) when is_binary(hint) do
    hint = String.trim(hint)
    normalized = String.downcase(hint)

    cond do
      hint == "" -> nil
      match = Enum.find(items, &(&1["id"] == normalized)) -> match["id"]
      true -> Enum.find_value(items, &matching_item_id(normalized, &1))
    end
  end

  def resolve_item_id(_, _), do: nil

  defp matching_item_id(normalized, item) do
    id = item["id"]
    name = String.downcase(Map.get(item, "name", id))
    readable = String.replace(String.downcase(id), "_", " ")

    if item_name_matches?(normalized, readable, name), do: id
  end

  defp item_name_matches?(normalized, readable, name) do
    String.contains?(normalized, readable) or String.contains?(readable, normalized) or
      String.contains?(normalized, name) or String.contains?(name, normalized)
  end

  @doc """
  The stock entries of `raw` in one shape: id, name, price in copper and
  quantity. A sold-out entry (quantity 0) is no stock.

      iex> TalesForge.Items.Goods.Words.normalize_stock([%{"id" => "nail", "copper_value" => 1}, %{"id" => "ale", "quantity" => 0}])
      [%{"id" => "nail", "name" => "Nail", "price_copper" => 1, "quantity" => 1}]
  """
  @spec normalize_stock(term()) :: [map()]
  def normalize_stock(raw) when is_list(raw) do
    for %{} = entry <- raw,
        item_id = entry_id(entry),
        item_id != "",
        quantity = int_field(entry, ["quantity"], 1),
        quantity >= 1 do
      %{
        "id" => item_id,
        "name" => default_name(entry, item_id),
        "price_copper" => int_field(entry, ["price_copper", "copper_value"], 0),
        "quantity" => quantity
      }
    end
  end

  def normalize_stock(_), do: []

  @doc """
  The carried items of `raw` in one shape: id, name, value in copper and
  quantity (at least 1).

      iex> TalesForge.Items.Goods.Words.normalize_items([%{"id" => "rope"}])
      [%{"id" => "rope", "name" => "Rope", "copper_value" => 0, "quantity" => 1}]
  """
  @spec normalize_items(term()) :: [map()]
  def normalize_items(raw) when is_list(raw) do
    for %{} = entry <- raw, item_id = entry_id(entry), item_id != "" do
      %{
        "id" => item_id,
        "name" => default_name(entry, item_id),
        "copper_value" => int_field(entry, ["copper_value"], 0),
        "quantity" => max(1, int_field(entry, ["quantity"], 1))
      }
    end
  end

  def normalize_items(_), do: []

  @doc """
  The sale of a carried item, as a purchase takes its item and price from
  the stock: `"item_id"` is the item of `inventory` whose id is `item`, else
  the one `text` names. Empty when no carried item matches. The price is
  the buyer's.

  Playtest v319 on 2026-10-18 (drift session 464229eb): "I sell my mug of
  ale to Brenna" was a sale with no item.

      iex> inventory = [%{"id" => "ale_mug", "name" => "Mug of Ale", "copper_value" => 2}]
      iex> TalesForge.Items.Goods.Words.sale(nil, "I sell my mug of ale to Brenna", inventory)
      %{"item_id" => "ale_mug"}
      iex> TalesForge.Items.Goods.Words.sale("ale_mug", "I sell it", inventory)
      %{"item_id" => "ale_mug"}
      iex> TalesForge.Items.Goods.Words.sale(nil, "I sell my boots", inventory)
      %{}
  """
  @spec sale(String.t() | nil, String.t() | nil, [map()] | nil) :: map()
  def sale(item, text, inventory) do
    items = normalize_items(inventory)

    case resolve_item_id(item, items) || resolve_item_id(text, items) do
      nil -> %{}
      id -> %{"item_id" => id}
    end
  end

  @doc """
  The first amount in copper that `text` names ("5c", "5 copper"), else 0.

      iex> TalesForge.Items.Goods.Words.parse_copper_hint("I pay 5 copper")
      5
  """
  @spec parse_copper_hint(String.t()) :: non_neg_integer()
  def parse_copper_hint(text) when is_binary(text) do
    case Regex.run(~r/(\d+)\s*c(?:opper)?\b/i, text) do
      [_, digits] -> String.to_integer(digits)
      _ -> 0
    end
  end

  defp entry_id(entry), do: entry |> Map.get("id", "") |> to_string() |> String.trim()

  defp default_name(entry, item_id) do
    case Map.get(entry, "name") do
      name when is_binary(name) and name != "" -> name
      _ -> item_id |> String.replace("_", " ") |> String.capitalize()
    end
  end

  @doc "An integer field of `map`: the first of `keys` that holds one, else `default`."
  @spec int_field(term(), [String.t()], term()) :: term()
  def int_field(map, keys, default) when is_map(map) do
    Enum.find_value(keys, fn key ->
      case Map.get(map, key) do
        nil -> nil
        value when is_integer(value) -> value
        value when is_binary(value) -> String.to_integer(value)
        value when is_float(value) -> trunc(value)
        _ -> nil
      end
    end) || default
  end

  def int_field(_, _, default), do: default
end
