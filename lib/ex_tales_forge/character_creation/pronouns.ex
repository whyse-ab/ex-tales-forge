defmodule TalesForge.CharacterCreation.Pronouns do
  @moduledoc """
  The Pronouns part of the creation page
  (`docs/ui-suggestions/2026-12-03-portraits`, "Pronouns, on the direction A
  page"): three chips, he/him, she/her and they/them, or the player's own
  words, kept as they wrote them (on one line, at most #{40} characters).

  * The player's line sets a chip only when it holds the chip's exact phrase
    ("he/him") as their own: after a self-reference in the same sentence
    ("I use he/him", "I'm she/her", "my pronouns are they/them", "call me
    Brin, he/him") or standing alone between commas ("A dwarf, she/her").
    A line about someone else ("my brother is he/him") and a bare "he" set
    nothing.
  * The GM may send a chip, never other words (`parse/1`).
  * The heading of "How they carry themselves" follows the part. Own words
    and an empty part keep they/their: no conjugation is made up.
  """

  alias TalesForge.CharacterCreation.Pronouns.Claim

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
  The write for a chip phrase the player claims in their line, or none.

      iex> TalesForge.CharacterCreation.Pronouns.read("A dwarf, she/her, call her Brin")
      [{"pronouns", "she/her", "she/her"}]
      iex> TalesForge.CharacterCreation.Pronouns.read("I use he/him")
      [{"pronouns", "he/him", "he/him"}]
      iex> TalesForge.CharacterCreation.Pronouns.read("my brother is he/him")
      []
      iex> TalesForge.CharacterCreation.Pronouns.read("he is a dwarf")
      []
  """
  @spec read(String.t()) :: [{String.t(), String.t(), String.t()}]
  def read(line), do: Claim.read(line, @phrase)

  @doc "The heading of the carriage scales for the part's value."
  @spec heading(String.t() | nil) :: String.t()
  def heading("he/him"), do: "How he carries himself"
  def heading("she/her"), do: "How she carries herself"
  def heading(_other), do: "How they carry themselves"
end
