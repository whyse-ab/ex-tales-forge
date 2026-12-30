defmodule TalesForge.Game.Chronicle.Memories do
  @moduledoc """
  Earned memories (#1173, decision 0104). The engine books a `memory` fact for
  the player character when a chronicle event is worth keeping: a plot
  discovery (an item picked up, a lead from a character, a front that moves in
  view of the player) or a social beat (a first meeting, coin or an item given,
  a deal). Code writes the title and the text. It calls no AI. Pure.

  A `player` fact (`%{"fact" => "player", "who" => id}`) marks the player
  character. An earned memory has a stable `"key"`, so the same event books
  one memory only. A starting memory (`TalesForge.Game.Chronicle.Start.Memories`)
  has no key.

  The chronicle keeps every memory. The active window (`active/2`) is all
  starting memories and the newest `max(8, INT)` earned memories.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Memories.Mind
  alias TalesForge.Game.Chronicle.Skills
  alias TalesForge.World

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
    memories
    |> Enum.uniq()
    |> Enum.reject(
      &Enum.any?(Facts.facts(all, "memory"), fn s ->
        {s["who"], s["key"]} == {&1["who"], &1["key"]}
      end)
    )
  end

  @doc """
  The `memory` rows of each player character for the front `front` (id, name and
  definition) that made the move `move`, with no duplicate key. Only a move with a
  public fact (`public_facts_on`) books a memory: the player sees it, and a hidden
  move stays hidden.
  """
  @spec front([Facts.row()], map(), String.t()) :: [Facts.row()]
  def front(rows, %{id: id, name: name, definition: definition}, move) do
    case get_in(definition, ["public_facts_on", move, "text"]) do
      text when is_binary(text) ->
        memory = %{"key" => "front:#{id}:#{move}", "title" => capitalize(name), "text" => text}

        for(who <- players(rows), do: Map.put(memory, "who", who))
        |> fresh(rows)
        |> Enum.map(&row(Facts.tick(rows), &1))

      _no_public_fact ->
        []
    end
  end

  @doc """
  The `memory` rows of each player character for a sharp trust shift with a
  character on `turn_number`, with no duplicate key.
  """
  @spec mind([Facts.row()], map()) :: [Facts.row()]
  defdelegate mind(rows, info), to: TalesForge.Game.Chronicle.Memories.Mind, as: :build

  @doc """
  The active memories of `who`: every starting memory, then the newest
  `max(8, INT)` earned memories, newest first. The INT is on the `skills` fact.
  """
  @spec active([Facts.row()], String.t() | nil) :: %{starting: [map()], earned: [map()]}
  def active(rows, who) do
    int = get_in(Skills.sheet(rows, who), ["stats", "INT"])

    {earned, starting} =
      Enum.split_with(
        for(m = %{"who" => ^who} <- Facts.facts(rows, "memory"), do: m),
        & &1["key"]
      )

    shown = earned |> Enum.reverse() |> Enum.uniq_by(&shown_key/1) |> Enum.map(&retitle/1)

    %{starting: starting, earned: Enum.take(shown, capacity(int))}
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

  defp shown_key(%{"key" => "mind:" <> _, "text" => text}), do: {text}
  defp shown_key(memory), do: memory["key"]

  defp retitle(%{"key" => "mind:" <> _, "text" => text} = memory),
    do: %{memory | "title" => Mind.title(text)}

  defp retitle(memory), do: memory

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
    for(%{"fact" => "knows", "who" => ^who, "person" => other} <- facts, do: met(c, other)) ++
      for(%{"fact" => "hook.offered", "character" => ^who, "hook" => h} <- facts, do: lead(c, h)) ++
      for(%{"thing" => t, "place" => to} <- moved_items(c, facts), m = item(c, t, to), do: m) ++
      coin(c, facts)
  end

  # The `at` facts that move an item to a holder. A stack of 0 is an item that left.
  defp moved_items(c, facts) do
    for %{"fact" => "at", "thing" => t} = at <- facts,
        Map.get(at, "quantity", 1) > 0 and kind(c, t) == "item",
        do: at
  end

  defp met(c, character) do
    %{
      "key" => "met:#{character}",
      "title" => "Met #{name(c, character)}",
      "text" => "You met #{name(c, character)}#{at(c.all, character)}."
    }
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
          "You bought the #{name(c, item)} from #{name(c, other)} for #{World.money(-paid)}."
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
    paid = Map.get(c.purses, c.who, 0)

    if paid > 0,
      do:
        deal(
          c,
          "sold:#{item}:#{to}",
          "You sold the #{name(c, item)} to #{name(c, to)} for #{World.money(paid)}."
        ),
      else: %{
        "key" => "gave:#{item}:#{to}",
        "title" => "Gave #{name(c, item)} to #{name(c, to)}",
        "text" => "You gave the #{name(c, item)} to #{name(c, to)}."
      }
  end

  defp deal(c, key, text),
    do: %{"key" => key, "title" => "Deal with #{name(c, other(c))}", "text" => text}

  defp coin(c, facts) do
    moved? = Enum.any?(facts, &(&1["fact"] == "at" and kind(c, &1["thing"]) == "item"))
    paid = Map.get(c.purses, c.who, 0)
    other = other(c)

    if moved? == false and paid < 0 and kind(c, other) == "person" and
         Map.get(c.purses, other, 0) > 0,
       do: [
         %{
           "key" => "coin:#{other}",
           "title" => "Coin for #{name(c, other)}",
           "text" => "You gave #{World.money(-paid)} to #{name(c, other)}."
         }
       ],
       else: []
  end

  defp other(c), do: c.purses |> Map.keys() |> Enum.find(&(&1 != c.who))

  # " at <place name>" for the place of `who` on `rows`, or "" with no place name.
  defp at(rows, who) do
    place = List.last(for %{"thing" => ^who, "place" => p} <- Facts.facts(rows, "at"), do: p)

    name = get_in(Facts.world(rows), ["locations", place, "name"])
    if name, do: " at #{name}", else: ""
  end

  defp kind(c, id), do: get_in(c.things, [id, "kind"])
  defp name(c, id), do: get_in(c.things, [id, "name"]) || words(id)
  defp words(id), do: String.replace(to_string(id), "_", " ")
  defp capitalize(<<first::utf8, rest::binary>>), do: String.upcase(<<first::utf8>>) <> rest
  defp capitalize(text), do: text
end
