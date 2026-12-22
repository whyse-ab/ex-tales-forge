defmodule TalesForge.Game.Chronicle.Memories do
  @moduledoc """
  Earned memories (#1173, decision 0104). The engine books a `memory` fact for
  the player character when a chronicle event is worth keeping: a plot
  discovery (an item picked up, a lead from a person) or a social beat (a first
  meeting, coin or an item given, a deal). Code writes the title and the text.
  It calls no AI.

  An earned memory has a stable `"key"`, so the same event books one
  memory only. A starting memory (`TalesForge.Game.Chronicle.Start.Memories`)
  has no key.

  The chronicle keeps every memory. The active window (`active/3`) is all
  starting memories and the newest `max(8, INT)` earned memories.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks

  @fact "chronicle.fact"

  @doc "The `memory` rows that the new rows `new` earn on the chronicle `rows`, with no duplicate key."
  @spec earned([Facts.row()], [Facts.row()]) :: [Facts.row()]
  def earned(_rows, []), do: []

  def earned(rows, new) do
    all = rows ++ new

    seen =
      for m <- Facts.facts(all, "memory"), m["key"], into: MapSet.new(), do: {m["who"], m["key"]}

    tick = List.last(new).tick
    facts = for %{kind: @fact, payload: p} <- new, do: p

    for who <- players(all),
        memory <- beats(all, rows, facts, who),
        not MapSet.member?(seen, {who, memory["key"]}),
        uniq: true do
      payload = Map.merge(%{"fact" => "memory", "who" => who}, memory)
      %{kind: @fact, tick: tick, actor: nil, payload: payload}
    end
  end

  @doc """
  The active memories of `who` with the INT score `int`: every starting
  memory, then the newest `max(8, int)` earned memories, newest first.
  """
  @spec active([Facts.row()], String.t() | nil, term()) :: %{starting: [map()], earned: [map()]}
  def active(rows, who, int) do
    {earned, starting} =
      rows
      |> Facts.facts("memory")
      |> Enum.filter(&(&1["who"] == who))
      |> Enum.split_with(& &1["key"])

    %{starting: starting, earned: earned |> Enum.reverse() |> Enum.take(capacity(int))}
  end

  @doc """
  How many earned memories stay active: `max(8, INT)`.

      iex> TalesForge.Game.Chronicle.Memories.capacity(14)
      14
      iex> TalesForge.Game.Chronicle.Memories.capacity(5)
      8
      iex> TalesForge.Game.Chronicle.Memories.capacity(nil)
      10
  """
  @spec capacity(term()) :: pos_integer()
  def capacity(int), do: max(8, int(int))

  @doc "The INT score of a play sheet, 10 when it has none."
  @spec int(term()) :: integer()
  def int(n) when is_integer(n), do: n

  def int(n) when is_binary(n) do
    case Integer.parse(n) do
      {i, _} -> i
      :error -> 10
    end
  end

  def int(_), do: 10

  defp players(rows),
    do: for({id, %{"kind" => "person", "player" => true}} <- Facts.things(rows), do: id)

  defp beats(all, before, facts, who) do
    things = Map.new(Facts.things(all))
    purses = purse_changes(before, facts)

    for(%{"fact" => "knows", "who" => ^who, "person" => p} <- facts, do: met(all, p)) ++
      for(
        %{"fact" => "hook.offered", "character" => ^who, "hook" => h} <- facts,
        do: lead(all, h)
      ) ++
      items(before, facts, things, purses, who) ++
      coin(facts, things, purses, who)
  end

  defp met(all, person) do
    name = Facts.name(all, person)

    text =
      case place_name(all, person) do
        nil -> "You met #{name}."
        place -> "You met #{name} at #{place}."
      end

    %{"key" => "met:#{person}", "title" => "Met #{name}", "text" => text}
  end

  defp lead(all, id) do
    hook = Hooks.hook(all, id) || %{id: id, text: words(id), names: []}
    title = hook.names |> List.first(words(id)) |> capitalize()
    %{"key" => "hook:#{id}", "title" => "Lead: #{title}", "text" => hook.text}
  end

  defp items(before, facts, things, purses, who) do
    for %{"fact" => "at", "thing" => item, "place" => to} <- facts,
        get_in(things, [item, "kind"]) == "item",
        memory = item_beat(before, {item, to}, things, purses, who),
        do: memory
  end

  defp item_beat(before, {item, to}, things, purses, who) do
    name = name(things, item)
    other = counterpart(purses, who)
    paid = Map.get(purses, who, 0)

    cond do
      to == who and paid < 0 and other ->
        o = name(things, other)

        deal(
          "bought:#{item}:#{other}",
          o,
          "You bought the #{name} from #{o} for #{-paid} copper."
        )

      to == who ->
        place = place_name(before, who)
        where = if place, do: " at #{place}", else: ""

        %{
          "key" => "item:#{item}",
          "title" => capitalize(name),
          "text" => "You picked up the #{name}#{where}."
        }

      Facts.quantity(before, item, who) > 0 and get_in(things, [to, "kind"]) == "person" ->
        o = name(things, to)

        if paid > 0,
          do: deal("sold:#{item}:#{to}", o, "You sold the #{name} to #{o} for #{paid} copper."),
          else: %{
            "key" => "gave:#{item}:#{to}",
            "title" => "Gave #{name} to #{o}",
            "text" => "You gave the #{name} to #{o}."
          }

      true ->
        nil
    end
  end

  defp deal(key, other, text),
    do: %{"key" => key, "title" => "Deal with #{other}", "text" => text}

  defp coin(facts, things, purses, who) do
    moved? =
      Enum.any?(facts, &(&1["fact"] == "at" and get_in(things, [&1["thing"], "kind"]) == "item"))

    paid = Map.get(purses, who, 0)
    other = counterpart(purses, who)

    if (not moved? and paid < 0 and other) && Map.get(purses, other, 0) > 0 do
      o = name(things, other)

      [
        %{
          "key" => "coin:#{other}",
          "title" => "Coin for #{o}",
          "text" => "You gave #{-paid} copper to #{o}."
        }
      ]
    else
      []
    end
  end

  # The change of each purse in `facts`, by person.
  defp purse_changes(before, facts) do
    for %{"fact" => "purse", "who" => p, "copper" => c} <- facts, reduce: %{} do
      acc -> Map.put(acc, p, c - Facts.purse(before, p))
    end
  end

  defp counterpart(purses, who), do: purses |> Map.keys() |> Enum.find(&(&1 != who))

  defp place_name(rows, who) do
    place = for(%{"thing" => ^who, "place" => p} <- Facts.facts(rows, "at"), do: p) |> List.last()
    if place, do: get_in(Facts.world(rows), ["locations", place, "name"])
  end

  defp name(things, id), do: get_in(things, [id, "name"]) || words(id)
  defp words(id), do: String.replace(to_string(id), "_", " ")
  defp capitalize(<<first::utf8, rest::binary>>), do: String.upcase(<<first::utf8>>) <> rest
  defp capitalize(text), do: text
end
