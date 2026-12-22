defmodule TalesForge.Game.Chronicle.Commands.TradeWords do
  @moduledoc """
  The words of a trade in a `/say` (#989, #1138, #983). Pure: Elixir reads
  the words, and no LLM reads them. `Commands.PriceQuestion` uses these reads.
  """

  @show ~r/^(?:show|let\s+me\s+see|lets\s+see|can\s+i\s+see)\b/u

  @buy ~r/\b(?:ill\s+(?:take|have|buy)|i\s+(?:will\s+)?(?:take|buy|want)|take|buy|purchase|give\s+me|deal)\b/u

  @pay ~r/\b(?:heres|here\s+is|here\s+are|pay|paying|hand|handing|give|giving|take\s+this|for\s+it|for\s+you)\b/u

  @amount ~r/\b(\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty)\s+(coppers?|silvers?|gold)\b/u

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

  @units %{"copper" => 1, "silver" => 10, "gold" => 500}

  # Words of an item name that do not name the item ("Bowl of Stew" is stew).
  @generic ~w(a an the of and bowl mug cup flask bottle coil quiver piece plate)

  @doc """
  The trade that normalized `text` asks with no question: `:show`
  ("Show me the short sword"), `:buy` ("I'll take the short sword"), or nil.
  """
  @spec intent(String.t()) :: :show | :buy | nil
  def intent(text) do
    cond do
      Regex.match?(@show, text) -> :show
      Regex.match?(@buy, text) -> :buy
      true -> nil
    end
  end

  @doc """
  The copper of the coins that normalized `text` hands over ("Here's six
  silver for it" is 60), or nil. The amount is copper (decision 0081).
  """
  @spec paid(String.t()) :: pos_integer() | nil
  def paid(text) do
    with true <- Regex.match?(@pay, text),
         [_, n, unit] <- Regex.run(@amount, text) do
      count(n) * @units[String.trim_trailing(unit, "s")]
    else
      _no_payment -> nil
    end
  end

  defp count(n) do
    case Integer.parse(n) do
      {q, ""} -> q
      _word -> @numbers[n]
    end
  end

  @doc """
  True when `text` names the item `name`: its whole name, or one of its
  own words ("bread" names "Bread and Cheese"), also with a plural "s".
  """
  @spec names?(String.t(), String.t()) :: boolean()
  def names?(text, name) do
    name = normalize(name)
    own = String.split(name) -- @generic

    [name | own]
    |> Enum.reject(&(&1 == ""))
    |> Enum.any?(fn word ->
      Regex.match?(~r/\b#{Regex.escape(word)}s?\b/u, text)
    end)
  end

  @doc "The words in lower case, with no apostrophes, joined by one space."
  @spec normalize(String.t()) :: String.t()
  def normalize(text) do
    text
    |> String.downcase()
    |> String.replace(["’", "'"], "")
    |> String.split(~r/[^\p{L}\p{N}]+/u, trim: true)
    |> Enum.join(" ")
  end
end
