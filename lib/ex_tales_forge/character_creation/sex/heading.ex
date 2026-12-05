defmodule TalesForge.CharacterCreation.Sex.Heading do
  @moduledoc """
  The heading of the carriage scales on the creation page. Once the sex is
  set it uses the name ("How Gav carries himself" / "herself"), or "he" /
  "she" when there is no name yet. Before the sex is set it is "Bearing".
  Slick's proposal has no unset heading.
  """

  @doc """
  The heading for a sex and an optional name.

      iex> alias TalesForge.CharacterCreation.Sex.Heading
      iex> Heading.text("male", "Gav")
      "How Gav carries himself"
      iex> Heading.text("female", "Brin")
      "How Brin carries herself"
      iex> Heading.text(nil, "Gav")
      "Bearing"
  """
  @spec text(String.t() | nil, String.t() | nil) :: String.t()
  def text(sex, name \\ nil)
  def text("male", name), do: "How #{who(name, "he")} carries himself"
  def text("female", name), do: "How #{who(name, "she")} carries herself"
  def text(_other, _name), do: "Bearing"

  defp who(name, fallback) when is_binary(name) do
    case String.trim(name) do
      "" -> fallback
      trimmed -> trimmed
    end
  end

  defp who(_name, fallback), do: fallback
end
