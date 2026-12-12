defmodule TalesForge.Game.StateFacts.Who do
  @moduledoc """
  The short, static fact that tells the play GM how to refer to the character.
  With a name and a sex it is `The player character Gav is a man (he/him).`
  or `… is a woman (she/her).`. When sex is not set it is
  `The player character is Gav.`, with no sex claim. With no name there is
  no line (that cannot happen after Begin).
  """

  alias TalesForge.Characters.Creation.Sex

  @doc """
  The fact line for a world-state character map, or `nil` when there is no name.

      iex> alias TalesForge.Game.StateFacts.Who
      iex> Who.line(%{"name" => "Gav", "sex" => "male"})
      "The player character Gav is a man (he/him)."
      iex> Who.line(%{"name" => "Gav", "sex" => "female"})
      "The player character Gav is a woman (she/her)."
      iex> Who.line(%{"name" => "Gav"})
      "The player character is Gav."
      iex> Who.line(%{})
      nil
  """
  @spec line(map()) :: String.t() | nil
  def line(character) do
    case name(character) do
      nil -> nil
      name -> line_for(Sex.of_definition(character), name)
    end
  end

  defp line_for("male", name), do: "The player character #{name} is a man (he/him)."
  defp line_for("female", name), do: "The player character #{name} is a woman (she/her)."
  defp line_for(_unset, name), do: "The player character is #{name}."

  defp name(%{"name" => name}) when is_binary(name) do
    case String.trim(name) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp name(_character), do: nil
end
