defmodule TalesForge.Game.Chronicle.Start.Goods do
  @moduledoc """
  The starting goods of a character (#922, #990, #1001), from its definition.

  A seller's `"stock"` goes in its stock holder
  (`TalesForge.Game.Chronicle.Start.Containers`), with a `price` fact for each
  stock price. A character's `"inventory"` is what it carries. A seller
  carries its inventory apart from its stock, so it is not for sale (Brenna's
  lockbox key). An `"owns"` list gives one `owns` fact for each container that
  the character owns (decision 0057).
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Start.Containers

  @typedoc "One stack of starting goods and its holder."
  @type goods :: %{
          id: String.t(),
          name: String.t(),
          quantity: integer(),
          price: integer() | nil,
          value: integer() | nil,
          appearance: String.t() | nil,
          holder: String.t() | nil
        }

  @doc """
  The goods of `definition` for the character `who`: the stock at `holder`,
  then the inventory with `who`. Empty stacks are left out.
  """
  @spec of(map(), String.t(), String.t() | nil) :: [goods()]
  def of(definition, who, holder) do
    catalogue = Map.new(Characters.item_catalogue(), &{&1["id"], &1})

    [{definition["stock"], holder}, {definition["inventory"], who}]
    |> Enum.flat_map(fn {list, at} ->
      for item <- List.wrap(list), do: goods(item, at, catalogue)
    end)
    |> Enum.filter(&(&1.quantity > 0))
  end

  @doc "The `thing`, `at` and `price` facts of `goods` for the character `who`."
  @spec facts(String.t(), [goods()]) :: [map()]
  def facts(who, goods), do: Enum.flat_map(goods, &item_facts(who, &1))

  @doc "One `owns` fact for each container in the `\"owns\"` list of `definition`."
  @spec owns(String.t(), map()) :: [map()]
  def owns(who, definition) do
    for container <- definition["owns"] || [],
        do: %{"fact" => "owns", "owner" => who, "container" => container}
  end

  # A catalogue value is the value of an item with no stock price. The
  # appearance comes from the catalogue (#1022).
  defp goods(item, holder, catalogue) do
    raw = if is_struct(item), do: Map.from_struct(item), else: item
    item = Map.new(raw, fn {k, v} -> {to_string(k), v} end)

    %{
      id: item["id"],
      name: item["name"] || item["id"],
      quantity: item["quantity"] || 1,
      price: item["price_copper"],
      value: item["copper_value"] || catalogue[item["id"]]["copper_value"],
      appearance: catalogue[item["id"]]["appearance"],
      holder: holder
    }
  end

  defp item_facts(who, goods) do
    thing =
      %{"fact" => "thing", "id" => goods.id, "name" => goods.name, "kind" => "item"}
      |> then(&if goods.value, do: Map.put(&1, "copper_value", goods.value), else: &1)
      |> Containers.put_appearance(goods.appearance)

    at = %{
      "fact" => "at",
      "thing" => goods.id,
      "place" => goods.holder,
      "quantity" => goods.quantity
    }

    price = %{"fact" => "price", "seller" => who, "item" => goods.id, "copper" => goods.price}
    [thing, at | if(goods.price, do: [price], else: [])]
  end
end
