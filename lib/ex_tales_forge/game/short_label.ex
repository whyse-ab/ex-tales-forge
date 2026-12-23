defmodule TalesForge.Game.ShortLabel do
  @moduledoc """
  The short label of a stranger in the Present panel (#1184): 6 plain words
  or fewer, so the label fits the card with no "...". Pure.
  """

  @max 6
  @small ~w(a an the in of on at with and behind by to)

  @doc """
  The label `text` with spaces for underscores. A label of more than 6 words
  loses its leading article, keeps 6 words and drops small words at the end.

      iex> TalesForge.Game.ShortLabel.of("A stout woman in her forties behind the bar")
      "Stout woman in her forties"

      iex> TalesForge.Game.ShortLabel.of("tall_man_in_a_long_green_travel_coat")
      "Tall man in a long green"

      iex> TalesForge.Game.ShortLabel.of("a stranger")
      "a stranger"
  """
  @spec of(String.t()) :: String.t()
  def of(text) do
    words = text |> String.replace("_", " ") |> String.split()

    if length(words) <= @max,
      do: Enum.join(words, " "),
      else: words |> drop_article() |> Enum.take(@max) |> trim_end() |> upcase_first()
  end

  defp drop_article([word | rest]),
    do: if(String.downcase(word) in ~w(a an the), do: rest, else: [word | rest])

  defp trim_end(words) do
    words
    |> Enum.reverse()
    |> Enum.drop_while(&(String.downcase(&1) in @small))
    |> Enum.reverse()
    |> Enum.join(" ")
    |> String.trim_trailing(",")
  end

  defp upcase_first(text) do
    {first, rest} = String.split_at(text, 1)
    String.upcase(first) <> rest
  end
end
