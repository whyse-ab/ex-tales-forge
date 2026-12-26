defmodule TalesForge.Game.Chronicle.Commands.PickUp.Many do
  @moduledoc """
  Container and multi-item pickup helpers for `Commands.PickUp` (#1172,
  decision 0101), plus takeable-container names for Jev's item menu. Pure.
  """

  alias TalesForge.Game.Chronicle.Commands.Checks
  alias TalesForge.Game.Chronicle.Containers
  alias TalesForge.Game.Chronicle.Containers.Take
  alias TalesForge.Game.Chronicle.Exchange
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.ItemWords

  @doc "Item names in the chronicle plus visible open unowned non-empty containers here."
  @spec menu_items([Facts.row()], String.t(), [String.t()]) :: [String.t()]
  def menu_items(rows, actor, containers) do
    items = Enum.map(Facts.items(rows), &Facts.name(rows, &1))

    bundles =
      for id <- containers,
          Containers.open?(rows, id),
          Take.owner(rows, actor, id) == nil,
          Containers.contents(rows, id) != [],
          do: Facts.name(rows, id)

    Enum.uniq(items ++ bundles)
  end

  @doc """
  Resolves a `/pick up` target that is not directly in `seen.items`: an open
  container here (taking all its items), a visible alias or plural group, or a
  refusal.
  """
  @spec run([Facts.row()], {String.t(), map()}, {String.t(), :all | pos_integer()}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def run(rows, {actor, seen}, {word, want}) do
    case ItemWords.resolve(rows, seen.containers, word) do
      nil -> take_matching(rows, {actor, seen.items}, {word, want})
      container -> take_container(rows, {actor, seen.items}, container)
    end
  end

  @doc "Takes one known visible item `item` (quantity `want`) for `actor`."
  @spec take_one([Facts.row()], String.t(), {String.t(), :all | pos_integer()}) ::
          {:ok, [map()], String.t()} | {:refused, String.t()}
  def take_one(rows, actor, {item, want}) do
    holder = Take.takeable(rows, actor, item)

    with :ok <- unowned(rows, actor, holder),
         {:ok, n} <- Checks.amount(rows, {item, holder, want}) do
      {:ok, move_one(rows, actor, {item, holder, n}),
       "You pick up #{Checks.what(rows, {item, n}, want)}#{from(rows, holder)}."}
    end
  end

  defp take_container(rows, {actor, seen_items}, container) do
    if Containers.open?(rows, container) do
      with :ok <- unowned(rows, actor, container) do
        move_container_items(rows, {actor, seen_items}, container)
      end
    else
      {:refused, "the #{Facts.name(rows, container)} is closed"}
    end
  end

  defp move_container_items(rows, {actor, seen_items}, container) do
    items =
      for %{id: id, quantity: q} <- Containers.contents(rows, container),
          id in seen_items,
          q > 0,
          do: {id, q}

    if items == [] do
      {:refused, "the #{Facts.name(rows, container)} is empty"}
    else
      facts = Enum.flat_map(items, &move_one(rows, actor, {elem(&1, 0), container, elem(&1, 1)}))
      {:ok, facts, "You pick up #{join_items(rows, items)}#{from(rows, container)}."}
    end
  end

  defp take_matching(rows, {actor, seen_items}, {word, want}) do
    case ItemWords.matching(rows, seen_items, word) do
      [] -> not_seen(rows, actor, word)
      [single] -> take_one(rows, actor, {single, want})
      many -> take_many(rows, actor, many)
    end
  end

  defp take_many(rows, actor, items) do
    checked =
      for item <- items,
          holder = Take.takeable(rows, actor, item),
          holder != nil,
          do: {item, holder, unowned(rows, actor, holder)}

    case Enum.filter(checked, &match?({_, _, :ok}, &1)) do
      [] -> first_refusal(checked)
      allowed -> move_many(rows, actor, allowed)
    end
  end

  defp first_refusal(checked) do
    case Enum.find(checked, &match?({_, _, {:refused, _}}, &1)) do
      {_, _, refusal} -> refusal
      nil -> {:refused, "you see none of those here"}
    end
  end

  defp move_many(rows, actor, allowed) do
    moved =
      for {item, holder, :ok} <- allowed,
          {:ok, n} <- [Checks.amount(rows, {item, holder, :all})],
          do: {item, holder, n}

    facts = Enum.flat_map(moved, &move_one(rows, actor, &1))
    holders = moved |> Enum.map(&elem(&1, 1)) |> Enum.uniq()
    pairs = Enum.map(moved, &{elem(&1, 0), elem(&1, 2)})
    {:ok, facts, "You pick up #{join_items(rows, pairs)}#{from_holders(rows, holders)}."}
  end

  defp move_one(rows, actor, {item, holder, n}) do
    exchange = %Exchange{
      holder_a: holder,
      out_a: %{items: %{item => n}},
      holder_b: actor,
      out_b: %{}
    }

    Exchange.apply(rows, exchange)
  end

  defp unowned(rows, actor, holder) do
    case Take.owner(rows, actor, holder) do
      nil ->
        :ok

      owner ->
        {:refused, "that is #{Facts.name(rows, owner)}'s; ask #{Facts.name(rows, owner)} for it"}
    end
  end

  defp from_holders(rows, [single]), do: from(rows, single)
  defp from_holders(_rows, _many), do: ""

  defp from(rows, holder) do
    if Containers.container?(rows, holder),
      do: " from the #{Facts.name(rows, holder)}",
      else: ""
  end

  defp join_items(rows, items) do
    names = Enum.map(items, fn {id, n} -> Checks.what(rows, {id, n}, :all) end)

    case names do
      [one] -> one
      [a, b] -> "#{a} and #{b}"
      many -> "#{many |> Enum.drop(-1) |> Enum.join(", ")} and #{List.last(many)}"
    end
  end

  defp not_seen(rows, actor, word) do
    case Take.closed_holder(rows, actor, word) do
      nil -> {:refused, "you see no #{word} here"}
      container -> {:refused, "the #{Facts.name(rows, container)} is closed"}
    end
  end
end
