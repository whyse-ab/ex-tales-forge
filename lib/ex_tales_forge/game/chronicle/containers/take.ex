defmodule TalesForge.Game.Chronicle.Containers.Take do
  @moduledoc """
  Issue #997: what a person can take from the object tree
  (`TalesForge.Game.Chronicle.Containers`), and who owns a holder.

  A seller owns its stock container. A person owns the containers it
  carries. A trader's stock stays the trader's until a player buys it.
  Pure: nothing here writes.
  """

  alias TalesForge.Game.Chronicle.Containers

  @doc """
  Where `actor` can take the item `item` from: the holder here with the item
  that `actor` sees, or nil. The holder is the ground of the room or an open
  container here. A holder with no owner (`owner/3`) comes first.
  """
  @spec takeable([Containers.row()], String.t(), String.t()) :: String.t() | nil
  def takeable(rows, actor, item) do
    stacks = Containers.stacks(rows)

    open =
      for id <- Containers.visible(rows, actor).containers, Containers.open?(rows, id), do: id

    [Containers.holder(rows, actor) | open]
    |> Enum.filter(&(Map.get(stacks, {item, &1}, 0) > 0))
    |> Enum.sort_by(&(owner(rows, actor, &1) != nil))
    |> List.first()
  end

  @doc """
  The person that owns the holder `holder` for `actor`, or nil. A seller owns
  its stock container, and a person owns the containers of its `owns` facts
  (#1001), also for itself: these goods move only through a trade. A
  person owns the containers it carries, except for `actor` itself. A
  container in a container has the owner of the outer container. `actor`
  takes nothing from a holder with an owner.
  """
  @spec owner([Containers.row()], String.t(), String.t() | nil) :: String.t() | nil
  def owner(_rows, _actor, nil), do: nil

  def owner(rows, actor, holder) do
    seller =
      for %{"container" => ^holder} = f <-
            Containers.facts(rows, "stock_in") ++ Containers.facts(rows, "owns"),
          do: f["seller"] || f["owner"]

    outer = Containers.holder(rows, holder)

    cond do
      seller != [] -> hd(seller)
      outer == actor -> nil
      Containers.container?(rows, outer) -> owner(rows, actor, outer)
      outer in Containers.ids(rows, "person") -> outer
      true -> nil
    end
  end

  @doc "The closed container here that holds an item whose name or id is `word`, or nil."
  @spec closed_holder([Containers.row()], String.t(), String.t()) :: String.t() | nil
  def closed_holder(rows, actor, word) do
    names =
      Map.new(Containers.things(rows), fn {id, thing} ->
        {id, String.downcase(thing["name"] || id)}
      end)

    rows
    |> Containers.visible(actor)
    |> Map.fetch!(:containers)
    |> Enum.reject(&Containers.open?(rows, &1))
    |> Enum.find(fn container ->
      Enum.any?(
        Containers.contents(rows, container),
        &(word in [&1.id, Map.fetch!(names, &1.id)])
      )
    end)
  end
end
