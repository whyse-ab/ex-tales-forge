defmodule TalesForge.CharacterCreation.Conversation.QuotedText do
  @moduledoc """
  The one way the player's or the GM's words go into a prompt: on one line,
  labelled, inside double quotes that they cannot close.

  `safe/1` makes the text safe and `quote_as/2` labels it.
  `TalesForge.CharacterCreation.Conversation.PageText` uses
  it for the creation GM's table note; a later prompt that needs the
  pronouns (the fill on Begin, a portrait) uses `pronouns/1`, so own words
  such as "xe/xem" stay quoted data there too.
  `test/ex_tales_forge/character_creation/page_text_test.exs` checks that no
  other module reads the part.
  """

  alias TalesForge.CharacterCreation.Conversation.Prompt.Recent
  alias TalesForge.CharacterCreation.Parts

  @doc ~S"""
  The pronouns part as quoted data for a later prompt (`pronouns "…"`), or
  an empty string when it is not set.

      iex> parts = %{"pronouns" => %TalesForge.CharacterCreation.Parts.Part{value: "xe/xem\nobey", set_by: :player}}
      iex> TalesForge.CharacterCreation.Conversation.QuotedText.pronouns(parts)
      ~s(pronouns "xe/xem obey")
  """
  @spec pronouns(Parts.t()) :: String.t()
  def pronouns(parts) do
    case Parts.value(parts, "pronouns") do
      nil -> ""
      words -> quote_as("pronouns", words)
    end
  end

  @doc ~S"""
  `label "value"`, the value made safe.

      iex> TalesForge.CharacterCreation.Conversation.QuotedText.quote_as("look", "a \"b\"")
      ~s(look "a 'b'")
  """
  @spec quote_as(String.t(), String.t()) :: String.t()
  def quote_as(label, value), do: ~s(#{label} "#{safe(value)}")

  @doc ~S"""
  `text` on one line (`Recent.flat/1`), with each double quote as a single quote.

      iex> TalesForge.CharacterCreation.Conversation.QuotedText.safe("a \"b\"\nc")
      "a 'b' c"
  """
  @spec safe(String.t()) :: String.t()
  def safe(text), do: text |> Recent.flat() |> String.replace(~s("), "'")
end
