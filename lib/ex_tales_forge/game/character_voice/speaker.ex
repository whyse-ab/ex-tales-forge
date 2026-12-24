defmodule TalesForge.Game.CharacterVoice.Speaker do
  @moduledoc """
  How the NPC of the NPC Actor call sees the character (#1204): the name
  only when the NPC knows it (`TalesForge.Game.Chronicle.Names.knows?/3`),
  the sex when it is set, as in `TalesForge.Game.Checks.StateFacts.Who`,
  and the appearance when it is set.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names

  @doc """
  The lines for the NPC `me`, or nil. `player` is the chronicle id of the
  character and `character` is its world-state map.

      "The person speaking to you is Maren Hald, a woman (she/her)."
  """
  @spec line([Facts.row()], String.t(), {String.t() | nil, map() | nil}) :: String.t() | nil
  def line(_rows, _me, {nil, _character}), do: nil

  def line(rows, me, {player, character}) do
    name = if Names.knows?(rows, me, player), do: Facts.name(rows, player)
    looks = Names.appearance(rows, player)

    [who([name, sex(Characters.sex(character || %{}))]), looks && "They look like this: #{looks}"]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n")
  end

  defp who(parts) do
    case Enum.reject(parts, &is_nil/1) do
      [] -> nil
      parts -> "The person speaking to you is #{Enum.join(parts, ", ")}."
    end
  end

  defp sex("male"), do: "a man (he/him)"
  defp sex("female"), do: "a woman (she/her)"
  defp sex(_unset), do: nil

  @doc """
  The section of what the character says or asks this turn. `who` is the
  character as this NPC sees them (`TalesForge.Game.Chronicle.Names.shown/3`).
  """
  @spec this_turn(map(), String.t()) :: String.t()
  def this_turn(%{words: words} = said, who) do
    "## This turn\n#{upper_first(who)} says to you: <<player_text>>#{words}<</player_text>>#{said[:trade][:heard]}"
  end

  def this_turn(%{hook: hook}, who) when is_binary(hook),
    do: "## This turn\n#{upper_first(who)} asks you about this lead: #{hook}"

  defp upper_first(<<first::utf8, rest::binary>>), do: String.upcase(<<first::utf8>>) <> rest
end
