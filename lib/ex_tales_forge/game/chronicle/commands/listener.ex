defmodule TalesForge.Game.Chronicle.Commands.Listener do
  @moduledoc """
  The listener of a `/say` (#964, #1010, decision 0061). Pure.

  The listener is the person named, when that person is here. A person who
  is not here is refused. With no person named, the words go to the room:

    * with one other person here, that person is the listener;
    * with more people here, the person who answers the room
      (`answerer/3`) is the listener, or nil when the room answers as a
      group;
    * with nobody here, the engine refuses: "nobody here hears you".
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Traits

  @doc """
  The listener of the `/say` `command` on `rows`: `{:ok, person}`,
  `{:room, person}` for words to the room (`person` is nil when the room
  answers as a group), or a refusal.
  """
  @spec of([Facts.row()], Command.t()) ::
          {:ok, String.t()} | {:room, String.t() | nil} | {:refused, String.t()}
  def of(rows, %Command{actor: actor, who: who} = command) do
    here = Facts.perceived(rows, actor).people

    cond do
      who == nil -> room(rows, actor, here)
      who in here -> {:ok, who}
      who in Facts.people(rows) -> {:refused, "you see no #{Facts.word(rows, who)} here"}
      true -> {:refused, "you see no #{Command.typed(command, :who)} here"}
    end
  end

  defp room(_rows, _actor, [one]), do: {:ok, one}
  defp room(_rows, _actor, []), do: {:refused, "nobody here hears you"}
  defp room(rows, actor, many), do: {:room, answerer(rows, Facts.place(rows, actor), many)}

  @doc """
  The person of `people` who answers words to the room at `place`, or nil
  when the room answers as a group. The person whose occupation is the
  `keeper` of the place answers (at the inn, the innkeeper greets
  newcomers). When more people have that occupation, the person with the
  highest extraversion answers, then the highest agreeableness
  (`TalesForge.Game.Chronicle.Traits`).
  """
  @spec answerer([Facts.row()], String.t() | nil, [String.t()]) :: String.t() | nil
  def answerer(rows, place, people) do
    keeper = Facts.world(rows)["locations"][place]["keeper"]

    people
    |> Enum.filter(&(keeper != nil and Traits.of(rows, &1)["occupation"] == keeper))
    |> Enum.max_by(&social(Traits.of(rows, &1)), fn -> nil end)
  end

  defp social(traits), do: {traits["extraversion"] || 0, traits["agreeableness"] || 0}
end
