defmodule TalesForge.Game.StateFacts.Who do
  @moduledoc """
  The short, static fact that tells the play GM how to refer to the character:
  he, she, or the name when sex is not set.
  """

  alias TalesForge.CharacterCreation.Sex

  @doc "The word the fact line uses: he, she, the name, or unnamed."
  @spec of(map()) :: String.t()
  def of(character) do
    case Sex.of_definition(character) do
      "male" -> "he"
      "female" -> "she"
      nil -> name(character)
    end
  end

  @doc """
  The fact line for `of/1`.

      iex> alias TalesForge.Game.StateFacts.Who
      iex> Who.line("he")
      "The character is he."
      iex> Who.line("she")
      "The character is she."
      iex> Who.line("Gav")
      "The character is Gav."
  """
  @spec line(String.t()) :: String.t()
  def line("he"), do: "The character is he."
  def line("she"), do: "The character is she."
  def line(name), do: "The character is #{name}."

  defp name(%{"name" => name}) when is_binary(name) do
    case String.trim(name) do
      "" -> "unnamed"
      trimmed -> trimmed
    end
  end

  defp name(_character), do: "unnamed"
end
