defmodule TalesForge.Game.Bundle do
  @moduledoc """
  Several items in one buy: "the stew and the cheese" is one offer of both
  (`"items"`), and "stew or cheese" is the pick-one `"options"`
  (`TalesForge.Game.Offer`).

  The game finds the items only by the names (or last name words) of the stock
  of one present trader in the player's words, outside quotes, and logs each
  match. A last word that two items share names none of them. Two matches or
  more make a bundle; one match is the single-item buy.
  """

  require Logger

  alias TalesForge.Game.Quoted
  alias TalesForge.Game.Schemas.SingleAction

  @own ~w(item_id price_copper quantity options)

  @doc """
  The buy `action` with the items its words `text` name, or nil when they
  name no two items of one trader's stock. `stocks` is each present trader's
  stock by trader id. An action that has its `"items"` already (an accepted
  offer) is left alone.
  """
  @spec named(SingleAction.t(), %{String.t() => [map()]}, String.t() | nil) ::
          SingleAction.t() | nil
  def named(%SingleAction{parameters: %{"items" => _}}, _stocks, _text), do: nil

  def named(%SingleAction{} = action, stocks, text) do
    case sellers(stocks, seller(action), Quoted.strip(text)) do
      [{npc_id, ids}] ->
        Logger.info("buy names #{Enum.join(ids, ", ")} of #{npc_id} in #{inspect(text)}")
        %{action | parameters: choose(action.parameters || %{}, {npc_id, ids}, text)}

      _ ->
        nil
    end
  end

  @doc "The id of the first item of `stock` the words `text` (quotes already left out) name, or nil."
  @spec single(String.t() | nil, [map()]) :: String.t() | nil
  def single(text, stock), do: text |> items_named(stock) |> Enum.find_value(& &1["id"])

  @doc "The stock items of `ids` as offer items with their prices, and the sum, or `:error`."
  @spec priced([map()], [String.t()]) :: {:ok, [map()], non_neg_integer()} | :error
  def priced(stock, ids) do
    items = Enum.map(ids, fn id -> Enum.find(stock, &(&1["id"] == id)) end)

    if nil in items do
      :error
    else
      legs = Enum.map(items, &%{"item" => goods(&1), "price" => &1["price_copper"] || 0})
      {:ok, legs, legs |> Enum.map(& &1["price"]) |> Enum.sum()}
    end
  end

  @doc "What the seller `giver` says of the bundle `items` for `price`."
  @spec text(String.t(), [map()], non_neg_integer()) :: String.t()
  def text(giver, items, price) do
    sold = Enum.map_join(items, ", and ", &"#{&1["item"]["name"]} for #{&1["price"]}c")
    "#{giver} sells #{sold}, #{price}c in all"
  end

  @doc "The buy that accepts the stored offer of `items` (`priced/2`): each at its stock price."
  @spec accepting(map()) :: SingleAction.t()
  def accepting(%{"giver" => giver, "items" => items}) do
    ids = Enum.map(items, & &1["item"]["id"])
    %SingleAction{action_type: :buy, target: giver, parameters: %{"items" => ids}}
  end

  @doc """
  The transaction `t` after the buy of each of `ids` at its stock price, by
  `decide` (one item, `{:ok, t}` or `{:error, reason}`): all of them or, when
  one fails, that error and nothing else.
  """
  @spec buy_each(map(), [String.t()], (map() -> {:ok, map()} | term())) :: {:ok, map()} | term()
  def buy_each(%{action: action} = t, ids, decide) do
    bought =
      Enum.reduce_while(ids, {:ok, %{t | applied: []}}, fn id, {:ok, so_far} ->
        case decide.(%{so_far | action: leg(action, id)}) do
          {:ok, done} ->
            {:cont, {:ok, %{done | action: action, applied: so_far.applied ++ done.applied}}}

          failed ->
            {:halt, failed}
        end
      end)

    with {:ok, done} <- bought, do: {:ok, %{done | applied: [Enum.join(done.applied, "; ")]}}
  end

  defp leg(%{parameters: params} = action, id),
    do: %{
      action
      | parameters: params |> Map.drop(~w(items named_price)) |> Map.put("item_id", id)
    }

  defp goods(item), do: %{"id" => item["id"], "name" => item["name"], "quantity" => 1}

  defp seller(%SingleAction{target: target, parameters: params}),
    do: to_string(Map.get(params || %{}, "npc_id") || target)

  # The traders with two items or more named: the named seller's, else all.
  defp sellers(stocks, named, words) do
    stocks = if Map.has_key?(stocks, named), do: Map.take(stocks, [named]), else: stocks

    for {id, stock} <- stocks,
        [_, _ | _] = items <- [items_named(words, stock)],
        do: {id, Enum.map(items, & &1["id"])}
  end

  # "Stew or cheese" offers a pick of them, anything else all of them.
  defp choose(params, {npc_id, ids}, text) do
    either? = Regex.match?(~r/\bor\b/, text |> Quoted.strip() |> String.downcase())
    key = if either?, do: "options", else: "items"
    params |> Map.drop(@own) |> Map.merge(%{"npc_id" => npc_id, key => ids})
  end

  # An item is named by its whole name ("bread and cheese") or by the last
  # word of its name ("stew", "cheese") when no other item of the stock ends
  # in it: "a loaf of bread" is no item of a stock that has Bread and Cheese.
  defp items_named(text, stock) do
    spoken = text |> split() |> Enum.join(" ") |> then(&" #{&1} ")
    ends = Enum.frequencies_by(stock, &last_word/1)

    Enum.filter(stock, fn item ->
      String.contains?(spoken, " #{item["name"] |> split() |> Enum.join(" ")} ") or
        (String.contains?(spoken, " #{last_word(item)} ") and ends[last_word(item)] == 1)
    end)
  end

  defp last_word(item), do: item["name"] |> split() |> List.last()

  defp split(text),
    do: ~r/[a-z]+/ |> Regex.scan(String.downcase(to_string(text))) |> List.flatten()
end
