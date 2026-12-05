defmodule TalesForge.CharacterCreation.Sex.Line do
  @moduledoc """
  What the player's line says about their own sex
  (`TalesForge.CharacterCreation.Read.aliases/2`): only a self-description sets
  it. A bare "he" or "she" does not.

  A sentence sets it with a whole word for it ("a young man", "a woman", "I'm
  a boy") or with the chip phrase "he/him" or "she/her", unless the sentence is
  about someone else ("my brother is a man", "Brin's sister, she/her") or the
  word is negated ("not a man"). The first sentence that does wins. "They/them"
  and own words set nothing. The words that named it are kept.
  """

  alias TalesForge.CharacterCreation.Read.Aliases

  @male ~w(man male boy lad he/him)
  @word ~r/(?<![\p{L}-])(man|woman|male|female|boy|girl|lad|lass|he\/him|she\/her)(?![\p{L}-])/iu
  @kin ~w(brother sister sibling mother mom mum father dad parent son daughter child wife husband
          partner spouse friend cousin uncle aunt nephew niece grandmother grandfather mentor
          master apprentice rival ally companion lover king queen captain lord lady)
  @other Regex.compile!(
           "\\b(my|his|her|their|our|your|\\p{L}+['’]s)\\s+(#{Enum.join(@kin, "|")})s?\\b",
           "iu"
         )

  @doc """
  The write for the line's self-description, or none.

      iex> alias TalesForge.CharacterCreation.Sex.Line
      iex> Line.read("a fast talking young man, ex-thief")
      [{"sex", "male", "man"}]
      iex> Line.read("My name is Brin, she/her")
      [{"sex", "female", "she/her"}]
      iex> {Line.read("he is a dwarf"), Line.read("my brother is a man"), Line.read("They/them")}
      {[], [], []}
  """
  @spec read(String.t()) :: [{String.t(), String.t(), String.t()}]
  def read(line) do
    line
    |> String.split(~r/[.!?;\n]/u)
    |> Enum.reject(&Regex.match?(@other, &1))
    |> Enum.find_value([], &named/1)
  end

  defp named(sentence) do
    @word
    |> Regex.scan(sentence, return: :index, capture: :all_but_first)
    |> Enum.map(fn [{at, len}] ->
      {binary_part(sentence, 0, at), binary_part(sentence, at, len)}
    end)
    |> Enum.find_value(fn {before, words} ->
      if not Aliases.negated?(before), do: [{"sex", sex(words), words}]
    end)
  end

  defp sex(words), do: if(String.downcase(words) in @male, do: "male", else: "female")
end
