defmodule TalesForge.Game.Chronicle.Commands.Go.Character do
  @moduledoc """
  Turning to a present character or refusing an absent known character on `/go`
  and `/walk` (#1309). Pure.
  """

  alias TalesForge.Game.Chronicle.Commands.Epithet
  alias TalesForge.Game.Chronicle.Commands.Named
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Rules.Movement

  @spec resolve({[Facts.row()], map(), String.t() | nil}, String.t(), String.t()) ::
          {:ok, [map()], String.t()} | {:refused, String.t()} | nil
  def resolve({rows, world, from}, actor, words) do
    here = Facts.perceived(rows, actor).people
    elsewhere = Facts.people(rows) -- [actor | here]

    cond do
      person = match_here(rows, here, words) ->
        {:ok, [%{"fact" => "said", "speaker" => actor, "listener" => person, "words" => ""}],
         "You turn to #{Facts.name(rows, person)}."}

      person = match_known({rows, actor}, elsewhere, words) ->
        not_here({rows, world}, {actor, from}, person)

      true ->
        nil
    end
  end

  defp match_here(_rows, [], _words), do: nil

  defp match_here(rows, here, words) do
    Epithet.addressed(rows, here, words) || Named.of(rows, here, words) ||
      resolve_person(rows, here, words)
  end

  defp match_known({rows, actor}, elsewhere, words) do
    person = Named.of(rows, elsewhere, words) || resolve_person(rows, elsewhere, words)

    if person != nil and
         (Names.knows?(rows, actor, person) or last_seen(rows, actor, person) != nil),
       do: person
  end

  defp resolve_person(rows, people, words) do
    wanted = words |> String.downcase() |> String.trim() |> String.replace_prefix("to ", "")
    Facts.resolve(rows, people, wanted)
  end

  defp not_here({rows, world}, {actor, from}, person) do
    name = Facts.name(rows, person)

    case last_seen(rows, actor, person) do
      place when is_binary(place) and place != from ->
        {:refused, "#{name} is not here; you last saw them at #{Movement.name(world, place)}"}

      _unknown ->
        {:refused, "#{name} is not here, and you do not know where they are"}
    end
  end

  defp last_seen(rows, actor, person) do
    {_a, _p, seen} =
      Enum.reduce(Facts.facts(rows, "at"), {nil, nil, nil}, fn fact, {a, p, seen} ->
        {a, p} = track_at(fact, {actor, person}, {a, p})
        {a, p, if(a != nil and a == p, do: a, else: seen)}
      end)

    seen
  end

  defp track_at(%{"thing" => actor, "place" => place}, {actor, _person}, {_a, p}), do: {place, p}
  defp track_at(%{"thing" => person, "place" => place}, {_actor, person}, {a, _p}), do: {a, place}
  defp track_at(_fact, _who, places), do: places
end
