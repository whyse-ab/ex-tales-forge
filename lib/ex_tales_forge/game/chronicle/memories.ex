defmodule TalesForge.Game.Chronicle.Memories do
  @moduledoc """
  Earned memories (#1173, decision 0104). The engine books a `memory` fact for
  the player character when a chronicle event is worth keeping: a plot
  discovery (an item picked up, a lead from a person) or a social beat (a first
  meeting, coin or an item given, a deal). Code writes the title and the text.
  It calls no AI. Pure.

  A `player` fact (`%{"fact" => "player", "who" => id}`) marks the player
  character. An earned memory has a stable `"key"`, so the same event books
  one memory only. A starting memory (`TalesForge.Game.Chronicle.Start.Memories`)
  has no key.

  The chronicle keeps every memory. The active window (`active/2`) is all
  starting memories and the newest `max(8, INT)` earned memories.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Skills

  @fact "chronicle.fact"

  @doc "The `memory` rows that the new rows `new` earn on the chronicle `rows`, with no duplicate key."
  @spec earned([Facts.row()], [Facts.row()]) :: [Facts.row()]
  def earned(_rows, []), do: []

  def earned(rows, new) do
    all = rows ++ new
    facts = for %{kind: @fact, payload: p} <- new, do: p

    for(
      who <- players(all),
      m <- beats(context({all, rows}, facts, who), facts),
      do: Map.put(m, "who", who)
    )
    |> fresh(all)
    |> Enum.map(&row(List.last(new).tick, &1))
  end

  # The memories with a key that the chronicle does not have yet, once each.
  defp fresh(memories, all) do
    seen = MapSet.new(Facts.facts(all, "memory"), &{&1["who"], &1["key"]})
    memories |> Enum.uniq() |> Enum.reject(&MapSet.member?(seen, {&1["who"], &1["key"]}))
  end

  @doc """
  The active memories of `who`: every starting memory, then the newest
  `max(8, INT)` earned memories, newest first. The INT is on the `skills` fact.
  """
  @spec active([Facts.row()], String.t() | nil) :: %{starting: [map()], earned: [map()]}
  def active(rows, who) do
    int = get_in(Skills.sheet(rows, who), ["stats", "INT"])

    {earned, starting} =
      rows
      |> Facts.facts("memory")
      |> Enum.filter(&(&1["who"] == who))
      |> Enum.split_with(& &1["key"])

    %{starting: starting, earned: earned |> Enum.reverse() |> Enum.take(capacity(int))}
  end

  @doc """
  How many earned memories stay active: `max(8, INT)`, with INT 10 when there is none.

      iex> TalesForge.Game.Chronicle.Memories.capacity(14)
      14
      iex> TalesForge.Game.Chronicle.Memories.capacity(5)
      8
  """
  @spec capacity(term()) :: pos_integer()
  def capacity(int) when is_integer(int), do: max(8, int)
  def capacity(_int), do: 10

  defp row(tick, memory),
    do: %{kind: @fact, tick: tick, actor: nil, payload: Map.put(memory, "fact", "memory")}

  defp players(rows), do: for(%{"who" => who} <- Facts.facts(rows, "player"), uniq: true, do: who)

  defp context({all, before}, facts, who) do
    purses =
      for %{"fact" => "purse", "who" => p, "copper" => c} <- facts,
          into: %{},
          do: {p, c - Facts.purse(before, p)}

    %{all: all, before: before, things: Map.new(Facts.things(all)), purses: purses, who: who}
  end

  defp beats(%{who: who} = c, facts) do
    for(%{"fact" => "knows", "who" => ^who, "person" => p} <- facts, do: met(c, p)) ++
      for(%{"fact" => "hook.offered", "character" => ^who, "hook" => h} <- facts, do: lead(c, h)) ++
      for(
        %{"fact" => "at", "thing" => t, "place" => to} <- facts,
        kind(c, t) == "item",
        m = item(c, t, to),
        do: m
      ) ++
      coin(c, facts)
  end

  defp met(c, person) do
    name = name(c, person)
    text = "You met #{name}#{at(c.all, person)}."
    %{"key" => "met:#{person}", "title" => "Met #{name}", "text" => text}
  end

  defp lead(c, id) do
    hook = Hooks.hook(c.all, id) || %{text: words(id), names: []}
    title = hook.names |> List.first(words(id)) |> capitalize()
    %{"key" => "hook:#{id}", "title" => "Lead: #{title}", "text" => hook.text}
  end

  defp item(%{who: who} = c, item, who) do
    paid = Map.get(c.purses, who, 0)
    other = other(c)

    if paid < 0 and other,
      do:
        deal(
          c,
          "bought:#{item}:#{other}",
          "You bought the #{name(c, item)} from #{name(c, other)} for #{-paid} copper."
        ),
      else: found(c, item)
  end

  defp item(c, item, to) do
    if Facts.quantity(c.before, item, c.who) > 0 and kind(c, to) == "person",
      do: handed(c, item, to)
  end

  defp found(c, item) do
    name = name(c, item)

    %{
      "key" => "item:#{item}",
      "title" => capitalize(name),
      "text" => "You picked up the #{name}#{at(c.before, c.who)}."
    }
  end

  defp handed(c, item, to) do
    {name, o} = {name(c, item), name(c, to)}

    case Map.get(c.purses, c.who, 0) do
      paid when paid > 0 ->
        deal(c, "sold:#{item}:#{to}", "You sold the #{name} to #{o} for #{paid} copper.")

      _ ->
        %{
          "key" => "gave:#{item}:#{to}",
          "title" => "Gave #{name} to #{o}",
          "text" => "You gave the #{name} to #{o}."
        }
    end
  end

  defp deal(c, key, text),
    do: %{"key" => key, "title" => "Deal with #{name(c, other(c))}", "text" => text}

  defp coin(c, facts) do
    moved? = Enum.any?(facts, &(&1["fact"] == "at" and kind(c, &1["thing"]) == "item"))
    {paid, other} = {Map.get(c.purses, c.who, 0), other(c)}

    if not moved? and paid < 0 and Map.get(c.purses, other, 0) > 0,
      do: [
        %{
          "key" => "coin:#{other}",
          "title" => "Coin for #{name(c, other)}",
          "text" => "You gave #{-paid} copper to #{name(c, other)}."
        }
      ],
      else: []
  end

  defp other(c), do: c.purses |> Map.keys() |> Enum.find(&(&1 != c.who))

  # " at <place name>" for the place of `who` on `rows`, or "" with no place name.
  defp at(rows, who) do
    place = List.last(for %{"thing" => ^who, "place" => p} <- Facts.facts(rows, "at"), do: p)

    case get_in(Facts.world(rows), ["locations", place, "name"]) do
      nil -> ""
      name -> " at #{name}"
    end
  end

  defp kind(c, id), do: get_in(c.things, [id, "kind"])
  defp name(c, id), do: get_in(c.things, [id, "name"]) || words(id)
  defp words(id), do: String.replace(to_string(id), "_", " ")
  defp capitalize(<<first::utf8, rest::binary>>), do: String.upcase(<<first::utf8>>) <> rest
  defp capitalize(text), do: text
end
