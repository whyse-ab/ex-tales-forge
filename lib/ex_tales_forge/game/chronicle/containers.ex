defmodule TalesForge.Game.Chronicle.Containers do
  @moduledoc """
  Issue #990: the containers of the object tree on the chronicle
  (`TalesForge.Game.Chronicle`).

  Every item and person is in exactly one place: a room (on its ground), a
  container, a person, or `"gone"`. The `at` fact holds that one holder in
  `"place"`.

  A container is a thing of its own (`thing` fact, kind `container`). It is
  an item or a fixture, and it is `at` a room, a container or a person. Its
  state is two facts: `open` or `closed` (`%{"fact" => "open" | "closed",
  "thing" => id}`), and `locked` or `unlocked`. A container with no such fact
  is open and unlocked. A hidden container is out of sight until it is
  revealed (`TalesForge.Game.Chronicle.Containers.Sight`, #1009).

  A seller's stock is in the seller's stock container
  (`%{"fact" => "stock_in", "seller" => id, "container" => id}`). The seller
  owns it, and a person owns the containers it carries
  (`TalesForge.Game.Chronicle.Containers.Take`, #997).

  This module reads the raw rows and calls no other chronicle module
  except `Containers.Sight`.
  Pure: nothing here writes.
  """

  alias TalesForge.Game.Chronicle.Containers.Sight

  @fact "chronicle.fact"

  @typedoc "A chronicle row (`t:TalesForge.Game.Chronicle.Facts.row/0`)."
  @type row :: %{kind: String.t(), tick: integer(), actor: String.t() | nil, payload: map()}

  @doc "The payloads of the facts named `fact`, in chronicle order."
  @spec facts([row()], String.t()) :: [map()]
  def facts(rows, fact) do
    for %{kind: @fact, payload: %{"fact" => ^fact} = payload} <- rows, do: payload
  end

  @doc "The things the chronicle knows, by id, in the order they were added."
  @spec things([row()]) :: [{String.t(), map()}]
  def things(rows),
    do: rows |> facts("thing") |> Enum.map(&{&1["id"], &1}) |> Enum.uniq_by(&elem(&1, 0))

  @doc "The ids of the things of `kind` the chronicle knows, in chronicle order."
  @spec ids([row()], String.t()) :: [String.t()]
  def ids(rows, kind), do: for({id, %{"kind" => ^kind}} <- things(rows), do: id)

  @doc "True when `id` is a container."
  @spec container?([row()], String.t()) :: boolean()
  def container?(rows, id), do: id in ids(rows, "container")

  @doc "The holder of `thing`: the room, container or person it is `at`, `\"gone\"`, or nil."
  @spec holder([row()], String.t()) :: String.t() | nil
  def holder(rows, thing),
    do: List.last(for %{"thing" => ^thing, "place" => place} <- facts(rows, "at"), do: place)

  @doc "True when the container `id` is open: its last open or closed fact is not `closed`."
  @spec open?([row()], String.t()) :: boolean()
  def open?(rows, id), do: state(rows, {id, ~w(open closed)}, "open") == "open"

  @doc "True when the container `id` is locked: its last locked or unlocked fact is `locked`."
  @spec locked?([row()], String.t()) :: boolean()
  def locked?(rows, id), do: state(rows, {id, ~w(locked unlocked)}, "unlocked") == "locked"

  defp state(rows, {id, facts}, default),
    do:
      List.last(
        for(%{kind: @fact, payload: %{"fact" => f, "thing" => ^id}} <- rows, f in facts, do: f),
        default
      )

  @doc """
  The stacks: `%{{thing, holder} => quantity}`. An `at` fact with a quantity
  sets the stack of the item at that holder. An `at` fact without one moves
  the whole thing: the thing leaves every other holder, and 1 is here.
  """
  @spec stacks([row()]) :: %{{String.t(), String.t() | nil} => non_neg_integer()}
  def stacks(rows) do
    rows
    |> facts("at")
    |> Enum.reduce(%{}, fn at, stacks ->
      thing = at["thing"]
      stacks = if Map.has_key?(at, "quantity"), do: stacks, else: leave(stacks, thing)
      Map.put(stacks, {thing, at["place"]}, Map.get(at, "quantity", 1))
    end)
  end

  # The stacks without `thing`: it leaves every holder.
  defp leave(stacks, thing), do: Map.filter(stacks, fn {{id, _holder}, _q} -> id != thing end)

  @doc "The things `at` the holder `holder`: items and containers, with their quantities, in chronicle order."
  @spec contents([row()], String.t() | nil) :: [
          %{id: String.t(), name: String.t(), quantity: pos_integer()}
        ]
  def contents(rows, holder) do
    stacks = stacks(rows)

    for {id, %{"kind" => kind} = thing} <- things(rows),
        kind in ~w(item container),
        q = Map.get(stacks, {id, holder}, 0),
        q > 0,
        do: %{id: id, name: thing["name"] || id, quantity: q}
  end

  @doc "The containers `at` the holder `holder`, in chronicle order."
  @spec at([row()], String.t() | nil) :: [String.t()]
  def at(rows, holder),
    do: for(%{id: id} <- contents(rows, holder), container?(rows, id), do: id)

  @doc "The stock container of the seller `seller`, or nil when the seller has none."
  @spec stock_container([row()], String.t()) :: String.t() | nil
  def stock_container(rows, seller),
    do: List.last(for %{"seller" => ^seller, "container" => c} <- facts(rows, "stock_in"), do: c)

  @doc """
  What the person `actor` sees from the object tree, by id: the visible items
  (`items`), the visible containers (`containers`), and the other people at
  its place (`people`).

  The visible things are the things and containers in the room, the
  contents of open containers in the room, recursively, and open containers
  carried by people here with their contents. Nothing inside a closed
  container is visible. A hidden container that is not revealed to `actor`,
  and what is in it, is not visible.
  """
  @spec visible([row()], String.t()) :: %{
          items: [String.t()],
          containers: [String.t()],
          people: [String.t()]
        }
  def visible(rows, actor) do
    here = holder(rows, actor)
    people = people_here(rows, actor, here)
    carried = Enum.flat_map([actor | people], &carried_open(rows, &1))
    hidden = Sight.hidden(rows, actor)
    seen = walk(rows, contents(rows, here) ++ carried, hidden) -- hidden

    %{
      items: of_kind(rows, seen, "item"),
      containers: of_kind(rows, seen, "container"),
      people: people
    }
  end

  defp people_here(rows, actor, here),
    do: for(id <- ids(rows, "person"), id != actor and holder(rows, id) == here, do: id)

  defp of_kind(rows, seen, kind) do
    ids = ids(rows, kind)
    for(id <- seen, id in ids, do: id)
  end

  # The open containers that `person` carries, as things to see.
  defp carried_open(rows, person),
    do: for(id <- at(rows, person), open?(rows, id), do: %{id: id})

  # The ids of the things `todo` and, for each open container among them,
  # of what is inside it, after `seen`. A thing in `seen` (seen already, or
  # out of sight) is left out.
  defp walk(_rows, [], seen), do: Enum.reverse(seen)

  defp walk(rows, [%{id: id} | rest], seen) do
    if id in seen,
      do: walk(rows, rest, seen),
      else: walk(rows, inside(rows, id) ++ rest, [id | seen])
  end

  defp inside(rows, id),
    do: if(container?(rows, id) and open?(rows, id), do: contents(rows, id), else: [])
end
