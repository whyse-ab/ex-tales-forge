defmodule TalesForge.Game.Chronicle.Commands.Responder do
  @moduledoc """
  Who answers words to the room (#1015, decision 0062): the most likely
  responder among the people here. Pure.

    1. The person who spoke to the speaker most recently (`recent/3`).
    2. Else the keeper of the room (`keeper/3`).
    3. Else nobody: the words fall flat.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Traits

  @doc "The person of `people` who answers the words of `actor` to the room, or nil."
  @spec of([Facts.row()], String.t(), [String.t()]) :: String.t() | nil
  def of(rows, actor, people),
    do: recent(rows, actor, people) || keeper(rows, Facts.place(rows, actor), people)

  @doc """
  The person of `people` who spoke to `actor` most recently, or nil: the
  other person of the last `said` fact between `actor` and one of `people`.
  That is a person who said words to `actor`, or the listener of words of
  `actor`, who answered in a turn.
  """
  @spec recent([Facts.row()], String.t(), [String.t()]) :: String.t() | nil
  def recent(rows, actor, people) do
    rows
    |> Facts.facts("said")
    |> Enum.map(&other(&1, actor))
    |> Enum.filter(&(&1 in people))
    |> List.last()
  end

  defp other(%{"speaker" => actor, "listener" => listener}, actor), do: listener
  defp other(%{"speaker" => speaker, "listener" => actor}, actor), do: speaker
  defp other(_said, _actor), do: nil

  @doc """
  The keeper of the room at `place` among `people`, or nil: the person
  whose occupation is the `keeper` of the place (at the inn, the innkeeper
  greets newcomers). When more people have that occupation, the person with
  the highest extraversion answers, then the highest agreeableness
  (`TalesForge.Game.Chronicle.Traits`).
  """
  @spec keeper([Facts.row()], String.t() | nil, [String.t()]) :: String.t() | nil
  def keeper(rows, place, people) do
    keeper = Facts.world(rows)["locations"][place]["keeper"]

    people
    |> Enum.filter(&(keeper != nil and Traits.of(rows, &1)["occupation"] == keeper))
    |> Enum.max_by(&social(Traits.of(rows, &1)), fn -> nil end)
  end

  defp social(traits), do: {traits["extraversion"] || 0, traits["agreeableness"] || 0}
end
