defmodule TalesForge.Game.Chronicle.Commands.Go.Words do
  @moduledoc "Free text read as `/go` whose own words name a character and no place (#1312). Pure."

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Epithet
  alias TalesForge.Game.Chronicle.Commands.Go.Character
  alias TalesForge.Game.Chronicle.Commands.Named
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Rules.Movement

  @locate ~r/\b(?:locate|find)\b/iu

  @spec resolve([Facts.row()], Command.t()) ::
          {:ok, [map()], String.t()} | {:ok, [map()], String.t(), non_neg_integer()} | nil
  def resolve(rows, %Command{actor: actor, input: input} = command) when is_binary(input) do
    world = Facts.world(rows)

    if Command.slash?(command) or names_place?(world, input),
      do: nil,
      else: character({rows, actor}, input, {world, Facts.place(rows, actor)})
  end

  def resolve(_rows, _command), do: nil

  defp character({rows, actor}, input, {world, from}) do
    here = Facts.perceived(rows, actor).people
    elsewhere = Facts.people(rows) -- [actor | here]

    turn(
      {{rows, actor}, input, {world, from}},
      {named(rows, here, input), named(rows, elsewhere, input)}
    )
  end

  defp turn({{rows, actor}, input, {world, from}}, {person, _away}) when is_binary(person),
    do: Character.resolve({rows, world, from}, actor, input)

  defp turn({{rows, _actor}, input, {world, _from}}, {nil, person}) when is_binary(person) do
    if Regex.match?(@locate, input), do: where_is(rows, world, person)
  end

  defp turn(_call, _named), do: nil

  defp named(_rows, [], _input), do: nil

  defp named(rows, people, input),
    do: Epithet.addressed(rows, people, input) || Named.of(rows, people, input)

  defp where_is(rows, world, person) do
    name = Facts.name(rows, person)

    case Facts.place(rows, person) do
      place when is_binary(place) ->
        {:ok, [], "#{name} is at #{Movement.name(world, place)}.", 0}

      _none ->
        nil
    end
  end

  defp names_place?(world, input) do
    words =
      " " <> (input |> String.downcase() |> String.replace(~r/[^\p{L}\p{N}']+/u, " ")) <> " "

    world
    |> Movement.places()
    |> Enum.any?(fn {id, place} ->
      Enum.any?(Movement.terms(id, place), &String.contains?(words, " " <> &1 <> " "))
    end)
  end
end
