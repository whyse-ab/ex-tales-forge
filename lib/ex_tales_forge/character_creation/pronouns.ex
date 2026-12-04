defmodule TalesForge.CharacterCreation.Pronouns do
  @moduledoc """
  The Pronouns part of the creation page
  (`docs/ui-suggestions/2026-12-03-portraits`, "Pronouns, on the direction A
  page"): three chips, he/him, she/her and they/them, or the player's own
  words, kept as they wrote them (on one line, at most #{40} characters).

  * The player's line sets a chip only when it holds the chip's exact phrase
    ("he/him"). A bare "he" sets nothing.
  * The GM may send a chip, never other words (`parse/1`).
  * The heading of "How they carry themselves" follows the part. Own words
    and an empty part keep they/their: no conjugation is made up.
  """

  @chips ["he/him", "she/her", "they/them"]
  @max 40
  @phrase ~r/\b(he\/him|she\/her|they\/them)\b/iu

  @doc "The three chips, in page order."
  @spec chips() :: [String.t()]
  def chips, do: @chips

  @doc "The most characters the player's own words keep (#{@max})."
  @spec max_length() :: pos_integer()
  def max_length, do: @max

  @doc "A GM reply's pronouns: a chip, `nil`, or `{:error, :bad_pronouns}`."
  @spec parse(term()) :: {:ok, String.t() | nil} | {:error, :bad_pronouns}
  def parse(nil), do: {:ok, nil}
  def parse(chip) when chip in @chips, do: {:ok, chip}
  def parse(_other), do: {:error, :bad_pronouns}

  @doc """
  The write for a chip phrase in the player's line, or none.

      iex> TalesForge.CharacterCreation.Pronouns.read("A dwarf, she/her, call her Brin")
      [{"pronouns", "she/her", "she/her"}]
      iex> TalesForge.CharacterCreation.Pronouns.read("he is a dwarf")
      []
  """
  @spec read(String.t()) :: [{String.t(), String.t(), String.t()}]
  def read(line) do
    case Regex.run(@phrase, line, capture: :all_but_first) do
      [words] -> [{"pronouns", String.downcase(words), words}]
      nil -> []
    end
  end

  @doc "The heading of the carriage scales for the part's value."
  @spec heading(String.t() | nil) :: String.t()
  def heading("he/him"), do: "How he carries himself"
  def heading("she/her"), do: "How she carries herself"
  def heading(_other), do: "How they carry themselves"
end
