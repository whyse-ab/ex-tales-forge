defmodule TalesForge.CharacterCreation.Pronouns.Claim do
  @moduledoc """
  Whether the player's line claims a pronoun chip as their own
  (`TalesForge.CharacterCreation.Pronouns.read/1`): the chip phrase after a
  self-reference in the same sentence ("I use", "I'm", "my name is", "my
  pronouns are", "pronouns:", "call me", "go by"), with no one else named in
  between, or the
  phrase standing alone between commas ("A dwarf, she/her, …"). A sentence
  about someone else ("my brother is he/him", "My brother, he/him") claims
  nothing.
  """

  @self ~r/\b(i\s+use|i'?m|i\s+am|my\s+pronouns|pronouns|call\s+me|go\s+by|my\s+name(\s+is|'s)?|i'?m\s+called|i\s+am\s+called)\b/iu
  @kin ~w(brother sister sibling mother mom mum father dad parent son daughter child wife husband
          partner spouse friend cousin uncle aunt nephew niece grandmother grandfather mentor
          master apprentice rival ally companion lover king queen captain lord lady)
  @other Regex.compile!(
           "\\b(my\\s+(?!pronouns\\b|name\\b)|(his|her|their|our|your)\\s+(?!pronouns\\b))\\p{L}+\\s+(is|uses|goes|prefers)\\b" <>
             "|\\b(he|she|they)\\s+(is|are|uses|use)\\b" <>
             "|\\b(my|his|her|their|our|your)\\s+(#{Enum.join(@kin, "|")})s?\\b",
           "iu"
         )

  @doc "The write for the first chip phrase (`phrase`) the line claims, or none."
  @spec read(String.t(), Regex.t()) :: [{String.t(), String.t(), String.t()}]
  def read(line, phrase) do
    line
    |> String.split(~r/[.!?;\n]/u)
    |> Enum.find_value([], &claimed(&1, phrase))
  end

  defp claimed(sentence, phrase) do
    with [{at, len}] <- Regex.run(phrase, sentence, return: :index, capture: :all_but_first),
         {before, words, rest} = cut(sentence, at, len),
         true <- own?(before) or alone?(before, rest) do
      [{"pronouns", String.downcase(words), words}]
    else
      _ -> nil
    end
  end

  defp cut(sentence, at, len) do
    <<before::binary-size(at), words::binary-size(len), rest::binary>> = sentence
    {before, words, rest}
  end

  # The last self-reference before the phrase, and no one else named after it.
  defp own?(before) do
    case Regex.split(@self, before, include_captures: true, trim: true) |> Enum.reverse() do
      [cue] -> Regex.match?(@self, cue)
      [tail, cue | _] -> Regex.match?(@self, cue) and not Regex.match?(@other, tail)
      _ -> false
    end
  end

  # The phrase is a clause of its own: "A dwarf, she/her, …".
  defp alone?(before, rest) do
    blank? = &(String.trim(&1) == "")

    blank?.(List.last(String.split(before, ","))) and blank?.(hd(String.split(rest, ","))) and
      not Regex.match?(@other, before)
  end
end
