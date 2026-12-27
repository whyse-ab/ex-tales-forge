defmodule TalesForge.Game.Chronicle.Commands.Go do
  @moduledoc """
  `/go <place>` (alias `/walk`, #947): the actor moves to a place. The
  places of the world are `place` facts on the chronicle
  (`TalesForge.Game.Chronicle.Start.Places.facts/1`). The actor's place is its
  latest `at` fact. A move books a `move` fact and an `at` fact, and costs
  the travel ticks of the route (at least 1). A refusal books one
  `chronicle.refusal` and uses no tick. Players and NPCs use the same checks.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Go.Character
  alias TalesForge.Game.Chronicle.Commands.Grammar
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.GridWalk
  alias TalesForge.Game.Rules.Movement
  alias TalesForge.Game.Rules.Travel
  alias TalesForge.World

  @behaviour Grammar

  @out ~w(out outside leave)

  @impl true
  def grammar,
    do:
      Map.put(
        Grammar.new("/go", "Go to a place.", [Grammar.arg(:place, :place)]),
        :aliases,
        ["/walk"]
      )

  @impl true
  def parse(words), do: Grammar.parse(grammar(), words)

  @impl true
  def run(rows, actor, %Command{where: words}) do
    world = Facts.world(rows)
    from = Facts.place(rows, actor)

    case target(world, from, words) do
      {:ok, ^from} ->
        {:refused, "you are already at #{Movement.name(world, from)}"}

      {:ok, to} ->
        route(world, actor, {from, to})

      :unknown ->
        Character.resolve({rows, world, from}, actor, words) ||
          GridWalk.walk({rows, from}, words, :unknown)

      other ->
        GridWalk.walk({rows, from}, words, other)
    end
  end

  defp route(world, actor, {from, to}) do
    case Movement.route(world, from, to) do
      {:ok, stop} ->
        ticks = Travel.ticks(world, from, stop) || 1

        move = %{
          "fact" => "move",
          "who" => actor,
          "from" => from,
          "to" => stop,
          "ticks" => ticks
        }

        {:ok, [move, %{"fact" => "at", "thing" => actor, "place" => stop}],
         "You go to #{Movement.name(world, stop)}.", ticks}

      :error ->
        {:refused, "there is no way to #{Movement.name(world, to)} from here"}
    end
  end

  # The place the words name: the way out, a place by id, name or alias,
  # a spot of the room, or nothing known.
  defp target(world, from, words) do
    places = Movement.places(world)
    wanted = words |> String.downcase() |> String.trim() |> strip_article()

    named =
      Enum.find(Enum.sort(Map.keys(places)), fn id ->
        wanted in Movement.terms(id, Map.get(places, id, %{}))
      end)

    cond do
      words in @out -> way_out(world, from)
      named != nil -> {:ok, named}
      spot?(places, from, wanted) -> :spot
      true -> :unknown
    end
  end

  defp way_out(world, from) do
    case World.way_out(world, from, "out") do
      nil -> :unknown
      place -> {:ok, place}
    end
  end

  # A spot of the room: a fixture of the place, or a word of one.
  defp spot?(places, from, wanted) do
    places
    |> Map.get(from, %{})
    |> Map.get("fixtures", [])
    |> Enum.any?(fn fixture ->
      fixture = String.downcase(fixture)
      wanted == fixture or wanted in String.split(fixture)
    end)
  end

  defp strip_article("the " <> rest), do: rest
  defp strip_article(words), do: words
end
