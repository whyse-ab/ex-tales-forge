defmodule TalesForge.Items.Goods do
  @moduledoc """
  Items as the characters carry them: counting, adding and
  removing items by id. Coins counted in copper are in
  `TalesForge.World.Coins`. Pure.
  """

  alias TalesForge.Items.Goods.Words

  def item_quantity(items, item_id) do
    case find_item_index(items, item_id) do
      nil -> 0
      index -> int_field(Enum.at(items, index), ["quantity"], 0)
    end
  end

  def add_item(items, item) when is_map(item) do
    item_id = Map.fetch!(item, "id")
    qty = max(1, int_field(item, ["quantity"], 1))

    case find_item_index(items, item_id) do
      nil ->
        items ++ [Map.put(item, "quantity", qty)]

      index ->
        current = int_field(Enum.at(items, index), ["quantity"], 0)
        List.replace_at(items, index, Map.put(Enum.at(items, index), "quantity", current + qty))
    end
  end

  def remove_item(items, item_id, quantity \\ 1) do
    index = find_item_index(items, item_id)

    if is_nil(index) do
      raise ArgumentError, "Item '#{item_id}' not found."
    end

    current = int_field(Enum.at(items, index), ["quantity"], 0)

    if current < quantity do
      raise ArgumentError, "Not enough '#{item_id}' (have #{current}, need #{quantity})."
    end

    remaining = current - quantity

    if remaining <= 0 do
      List.delete_at(items, index)
    else
      List.replace_at(items, index, Map.put(Enum.at(items, index), "quantity", remaining))
    end
  end

  @doc false
  def find_item_index(items, item_id) do
    Enum.find_index(items, &(&1["id"] == item_id))
  end

  # The integer at the first of `keys` in `map` that has one, else `default` (`Words.int_field/3`).
  @doc false
  defdelegate int_field(map, keys, default), to: Words

  @doc "The stock entries of `raw` in one shape (`Words.normalize_stock/1`)."
  @spec normalize_stock(term()) :: [map()]
  defdelegate normalize_stock(raw), to: Words

  @doc "The carried items of `raw` in one shape (`Words.normalize_items/1`)."
  @spec normalize_items(term()) :: [map()]
  defdelegate normalize_items(raw), to: Words

  @doc "The sale of a carried item that `item` or `text` names (`Words.sale/3`)."
  @spec sale(String.t() | nil, String.t() | nil, [map()] | nil) :: map()
  defdelegate sale(item, text, inventory), to: Words

  @doc "The first amount in copper that `text` names, else 0 (`Words.parse_copper_hint/1`)."
  @spec parse_copper_hint(String.t()) :: non_neg_integer()
  defdelegate parse_copper_hint(text), to: Words

  @doc "The id of the item of `items` the words `hint` name, or nil (`Words.resolve_item_id/2`)."
  @spec resolve_item_id(String.t() | nil, [map()]) :: String.t() | nil
  defdelegate resolve_item_id(hint, items), to: Words
end
