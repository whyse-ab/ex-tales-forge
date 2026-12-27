defmodule TalesForge.Game.Chronicle.Agreement.Words do
  @moduledoc """
  The words of an agreement (#1276, #1310): whether a reply states terms,
  and whether the player's words accept them or swear to them.
  """

  @number "\\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty"
  @amount ~r/\b(#{@number})\s+(coppers?|silvers?|gold)\b/u

  @numbers %{
    "a" => 1,
    "an" => 1,
    "one" => 1,
    "two" => 2,
    "three" => 3,
    "four" => 4,
    "five" => 5,
    "six" => 6,
    "seven" => 7,
    "eight" => 8,
    "nine" => 9,
    "ten" => 10,
    "eleven" => 11,
    "twelve" => 12,
    "fifteen" => 15,
    "twenty" => 20
  }

  @accepts [
    ~r/(?<!\bno )(?<!\bnot )\bdeal\b(?!\s+with)/u,
    ~r/(?<!\bnot )\bagreed\b/u,
    ~r/(?<!\bnot )(?<!\bdont )\b(?:i|we)\s+(?:accept|agree)\b/u,
    ~r/(?<!\bnot )(?<!\bdont )(?<!\bnever )\b(?:i|we)\s+swear\b/u,
    ~r/\b(?:#{@number})\s+(?:coppers?|silvers?|gold)(?:\s+each)?\s+it\s+is\b/u
  ]

  @negated ~r/\b(?:no|not|dont|never|wont|refuse)\b/u
  @counter ~r/\b(?:how|what)\s+about\b|\binstead\b|\bcounter/u
  @oath ~r/\b(?:terms?|oaths?|swear|sworn|swears)\b/u
  @asks ~r/\b(?:is|are|was|were)\s+(?:that|this|it)\b|\b(?:what|why|who|whom|whose|which)\b/u
  @objects ~r/\b(?:robbery|insult|joke|ridiculous|outrageous|nonsense|unfair|theft)\b/u
  @yes ~w(yes aye yeah ok okay)
  @small ~w(a an the and or of to on in at by for with my your our it is that this i you we me us)

  @spec states_terms?(String.t()) :: boolean()
  def states_terms?(text) do
    text = normalize(text)
    amounts(text) != [] or Regex.match?(@oath, text)
  end

  @spec accepts?(String.t(), String.t()) :: boolean()
  def accepts?(words, terms) do
    said = normalize(words)
    terms = normalize(terms)
    stated = amounts(terms)
    named = amounts(said)

    states_terms?(terms) and
      (Enum.any?(@accepts, &Regex.match?(&1, said)) or repeats?(words, said, terms)) and
      not Regex.match?(@counter, said) and
      Enum.all?(named, &(&1 in stated))
  end

  defp repeats?(words, said, terms) do
    sentences = sentences(words)

    not Regex.match?(@negated, said) and
      Enum.all?(sentences, fn {sentence, ending} ->
        ending != "?" and not Regex.match?(@asks, sentence) and
          not Regex.match?(@objects, sentence) and
          (repeats_run?(sentence, terms) or yes_or_oath?(sentence))
      end) and
      Enum.any?(sentences, fn {sentence, _ending} -> repeats_run?(sentence, terms) end)
  end

  defp sentences(words) do
    ~r/([^,.!?;:…]+)([,.!?;:…]*)/u
    |> Regex.scan(words)
    |> Enum.map(fn [_, sentence | ending] -> {normalize(sentence), List.first(ending) || ""} end)
    |> Enum.reject(fn {sentence, _ending} -> sentence == "" end)
  end

  defp yes_or_oath?(sentence) do
    sentence in @yes or Enum.any?(@accepts, &Regex.match?(&1, sentence))
  end

  defp repeats_run?(sentence, terms) do
    said = " " <> terms <> " "

    sentence
    |> String.split()
    |> Enum.chunk_every(3, 1, :discard)
    |> Enum.any?(fn run ->
      String.contains?(said, " " <> Enum.join(run, " ") <> " ") and
        Enum.any?(run, &(&1 not in @small))
    end)
  end

  defp amounts(text) do
    for [_, n, unit] <- Regex.scan(@amount, text), do: {count(n), String.trim_trailing(unit, "s")}
  end

  defp count(n) do
    case Integer.parse(n) do
      {q, ""} -> q
      _word -> @numbers[n]
    end
  end

  defp normalize(text) do
    text
    |> String.downcase()
    |> String.replace(["’", "'"], "")
    |> String.split(~r/[^\p{L}\p{N}]+/u, trim: true)
    |> Enum.join(" ")
  end
end
