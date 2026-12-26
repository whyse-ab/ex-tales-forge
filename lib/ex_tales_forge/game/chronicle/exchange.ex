defmodule TalesForge.Game.Chronicle.Exchange do
  @moduledoc """
  Decision 0132 (#1291): one atomic zero-sum transfer of items and coins
  between two holders, each a character, a container or a place.
  """

  alias TalesForge.Game.Chronicle.Commands.Checks
  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.World

  defstruct [:holder_a, :holder_b, out_a: %{}, out_b: %{}, into_a: nil, into_b: nil]

  @type side :: %{
          optional(:coins) => non_neg_integer(),
          optional(:items) => %{String.t() => pos_integer()}
        }
  @type t :: %__MODULE__{
          holder_a: String.t(),
          holder_b: String.t(),
          out_a: side(),
          out_b: side(),
          into_a: String.t() | nil,
          into_b: String.t() | nil
        }

  @type reason ::
          {:low_inventory, String.t(), String.t(), non_neg_integer()}
          | {:cannot_pay, String.t(), integer(), integer()}
          | {:not_together, String.t(), String.t()}

  @spec feasible?([Facts.row()], t()) :: :ok | {:refused, reason()}
  def feasible?(rows, %__MODULE__{} = ex) do
    with :ok <- together(rows, ex),
         :ok <- holds_items(rows, ex.holder_a, ex.out_a),
         :ok <- holds_coins(rows, ex.holder_a, ex.out_a),
         :ok <- holds_items(rows, ex.holder_b, ex.out_b) do
      holds_coins(rows, ex.holder_b, ex.out_b)
    end
  end

  @spec apply([Facts.row()], t()) :: [map()]
  def apply(rows, %__MODULE__{} = ex) do
    item_facts(rows, ex) ++ coin_facts(rows, ex)
  end

  @spec commit([Facts.row()], String.t(), t()) :: {:ok, [map()]} | {:refused, String.t()}
  def commit(rows, actor, %__MODULE__{} = ex) do
    case feasible?(rows, ex) do
      :ok -> {:ok, __MODULE__.apply(rows, ex)}
      {:refused, reason} -> {:refused, message(rows, actor, reason)}
    end
  end

  defp item_facts(rows, ex) do
    into_a = ex.into_a || ex.holder_a
    into_b = ex.into_b || ex.holder_b

    deltas =
      %{}
      |> shift({items(ex.out_a), ex.holder_a, into_b})
      |> shift({items(ex.out_b), ex.holder_b, into_a})

    for {item, holder} <- order(ex, {into_a, into_b}),
        delta = Map.fetch!(deltas, {item, holder}),
        delta != 0 do
      %{
        "fact" => "at",
        "thing" => item,
        "place" => holder,
        "quantity" => Facts.quantity(rows, item, holder) + delta
      }
    end
  end

  @spec message([Facts.row()], String.t(), reason()) :: String.t()
  def message(rows, actor, {:low_inventory, holder, item, have}) do
    who = owner(rows, holder)

    cond do
      have > 0 and who == actor -> "you have only #{have} left"
      have > 0 -> "#{Facts.name(rows, who)} has only #{have} left"
      who == actor -> "you carry no #{Facts.name(rows, item)}"
      true -> "#{Facts.name(rows, who)} has no #{Facts.name(rows, item)}"
    end
  end

  def message(rows, actor, {:cannot_pay, holder, price, have}) do
    who = owner(rows, holder)

    if who == actor do
      "You can't pay #{World.money(price)} (you have #{World.money(have)})."
    else
      name = Facts.name(rows, who)
      "#{name} can't pay #{World.money(price)} (#{name} has #{World.money(have)})."
    end
  end

  def message(_rows, _actor, {:not_together, _a, _b}), do: "they are not in the same place"

  defp together(rows, ex) do
    a = spot(rows, ex.holder_a)
    b = spot(rows, ex.holder_b)

    apart = place?(rows, a) and place?(rows, b) and a != b

    if not apart or "gone" in [ex.holder_a, ex.holder_b, ex.into_a, ex.into_b],
      do: :ok,
      else: {:refused, {:not_together, ex.holder_a, ex.holder_b}}
  end

  defp spot(rows, holder, seen \\ [])
  defp spot(_rows, holder, _seen) when holder in [nil, "gone"], do: holder

  defp spot(rows, holder, seen) do
    parent = Containers.holder(rows, holder)

    cond do
      holder in seen -> holder
      place?(rows, holder) or parent == nil -> holder
      true -> spot(rows, parent, [holder | seen])
    end
  end

  defp place?(rows, holder), do: Map.has_key?(Facts.world(rows)["locations"], holder)

  defp holds_items(rows, holder, side) do
    Enum.find_value(items(side), :ok, fn {item, n} ->
      have = Facts.quantity(rows, item, holder)
      if have < n, do: {:refused, {:low_inventory, holder, item, have}}
    end)
  end

  defp holds_coins(rows, holder, side) do
    need = Map.get(side, :coins, 0)
    who = owner(rows, holder)
    have = Facts.purse(rows, who)
    if need > have, do: {:refused, {:cannot_pay, who, need, have}}, else: :ok
  end

  defp owner(rows, holder) do
    case Enum.find(Containers.facts(rows, "stock_in"), &(&1["container"] == holder)) do
      %{"seller" => seller} -> seller
      nil -> holder
    end
  end

  defp items(side), do: Map.get(side, :items, %{})

  defp order(ex, {into_a, into_b}) do
    pairs =
      Enum.flat_map(Enum.sort(items(ex.out_a)), fn {item, _} ->
        [{item, ex.holder_a}, {item, into_b}]
      end) ++
        Enum.flat_map(Enum.sort(items(ex.out_b)), fn {item, _} ->
          [{item, ex.holder_b}, {item, into_a}]
        end)

    Enum.uniq(pairs)
  end

  defp shift(deltas, {items, from, to}) do
    Enum.reduce(items, deltas, fn {item, n}, acc ->
      acc
      |> Map.update({item, from}, -n, &(&1 - n))
      |> Map.update({item, to}, n, &(&1 + n))
    end)
  end

  defp coin_facts(rows, ex) do
    a = owner(rows, ex.holder_a)
    b = owner(rows, ex.holder_b)
    give_a = Map.get(ex.out_a, :coins, 0)
    give_b = Map.get(ex.out_b, :coins, 0)

    sides =
      if give_a > 0,
        do: [{a, give_b - give_a}, {b, give_a - give_b}],
        else: [{b, give_a - give_b}, {a, give_b - give_a}]

    sides
    |> Enum.reject(fn {_who, delta} -> delta == 0 end)
    |> Enum.uniq_by(&elem(&1, 0))
    |> Enum.map(fn {who, delta} ->
      Checks.purse_fact(who, Checks.change(Facts.purse(rows, who), delta))
    end)
  end
end
