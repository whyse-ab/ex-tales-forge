defmodule TalesForge.Game.Chronicle.Commands.Introduced do
  @moduledoc """
  A self-introduction in a `/say` (#1204). When the words have the full
  name or the first name of the speaker as a whole word, the listener knows
  that name from now on (`knows`, `TalesForge.Game.Chronicle.Names.know/3`).
  The match is in code, with no case. It makes no model call.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names

  @doc "The `knows` facts that the `said` fact `said` books: none, or the listener knows the speaker."
  @spec book([Facts.row()], map()) :: [map()]
  def book(_rows, %{"listener" => nil}), do: []

  def book(rows, %{"speaker" => speaker, "listener" => listener, "words" => words}) do
    if names?(words, Facts.name(rows, speaker)),
      do: elem(Names.know(rows, listener, speaker), 1),
      else: []
  end

  @spec names?(String.t(), String.t() | nil) :: boolean()
  def names?(words, name) do
    [name, name |> String.split() |> List.first()]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.any?(&Regex.match?(~r/(?<!\w)#{Regex.escape(&1)}(?!\w)/iu, words))
  end
end
