defmodule TalesForge.Game.Chronicle.Commands.Epithet do
  @moduledoc """
  The character that words address by a role or an epithet (#1144), such as
  "Innkeeper, ..." or "Goodwife, ...". Pure. No model call.

  Each epithet names an occupation. The last epithet in the words with a
  character of that occupation here wins, so in "Not you, Tomas. Goodwife, ..."
  the goodwife answers and Tomas does not.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Responder
  alias TalesForge.Game.Chronicle.Facts

  @epithets %{
    "innkeep" => ~w(goodwife innkeeper innkeep barkeep barkeeper host hostess headwoman),
    "smith" => ~w(smith blacksmith),
    "miner" => ~w(miner),
    "guild_steward" => ["guild man", "guildman", "steward"],
    "prospector" => ~w(prospector),
    "herbalist" => ["herb-wife", "herbwife", "herbalist"],
    "laborer" => ["drover", "stable lad", "laborer"],
    "soldier" => ~w(soldier guard)
  }

  @pairs for {occupation, names} <- @epithets, name <- names, do: {name, occupation}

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
    text = String.downcase(words)

    @pairs
    |> Enum.flat_map(fn {name, occupation} -> at(text, name, occupation) end)
    |> Enum.sort(:desc)
    |> Enum.find_value(fn {_at, occupation} ->
      Responder.likeliest(rows, characters, occupation)
    end)
  end

  defp at(text, name, occupation) do
    for [{index, _length}] <- Regex.scan(~r/\b#{Regex.escape(name)}\b/, text, return: :index),
        do: {index, occupation}
  end
end
