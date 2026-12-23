defmodule TalesForge.Game.Chronicle.Commands.Epithet do
  @moduledoc """
  The character that words address by a role or an epithet (#1144), such as
  "Innkeeper, ..." or "Goodwife, ...". Pure. No model call.

  Each epithet names an occupation, or one character by its own alias. The
  epithets of an occupation and the character aliases come from the active
  adventure (`TalesForge.World.occupations/1`, #1205), whose id is on the
  chronicle's `features` fact. A chronicle with no adventure id (booked
  before #1205) reads the default adventure, `crossroads_ledger`, as
  `TalesForge.Game.Context.adventure_id/1` does.

  The last epithet in the words with a character it names here wins, so in
  "Not you, Tomas. Goodwife, ..." the goodwife answers and Tomas does not.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Epithet.Match
  alias TalesForge.Game.Chronicle.Commands.Responder
  alias TalesForge.Game.Chronicle.Facts

  @default_adventure "crossroads_ledger"

  @doc """
  The character of `characters` who answers the words to the place in
  `command`, or nil: the character an epithet addresses, else `Responder.of/3`.
  """
  @spec answerer([Facts.row()], Command.t(), [String.t()]) :: String.t() | nil
  def answerer(rows, %Command{actor: speaker, words: words}, characters),
    do: addressed(rows, characters, words) || Responder.of(rows, speaker, characters)

  @doc """
  The character of `characters` that `words` address by a role or an epithet,
  or nil. More characters with the occupation: `Responder.likeliest/3` picks
  one.
  """
  @spec addressed([Facts.row()], [String.t()], String.t() | nil) :: String.t() | nil
  def addressed(_rows, _characters, nil), do: nil

  def addressed(rows, characters, words) do
    data = rows |> adventure() |> TalesForge.World.occupations()

    data
    |> Match.hits({rows, characters}, String.downcase(words))
    |> Enum.sort(:desc)
    |> Enum.find_value(&pick(rows, characters, elem(&1, 1)))
  end

  defp pick(rows, characters, {:occupation, occupation}),
    do: Responder.likeliest(rows, characters, occupation)

  defp pick(_rows, _characters, {:character, id}), do: id

  # The adventure of the chronicle, from its `features` fact.
  defp adventure(rows) do
    rows
    |> Facts.facts("features")
    |> List.last(%{})
    |> Map.get("adventure_id", @default_adventure)
  end
end
