defmodule TalesForge.Game.Checks.NarrationGuard.Prices do
  @moduledoc false

  alias TalesForge.Game.Checks.NarrationGuard.Trade

  @units %{
    "one" => 1,
    "two" => 2,
    "three" => 3,
    "four" => 4,
    "five" => 5,
    "six" => 6,
    "seven" => 7,
    "eight" => 8,
    "nine" => 9
  }
  @teens %{
    "ten" => 10,
    "eleven" => 11,
    "twelve" => 12,
    "thirteen" => 13,
    "fourteen" => 14,
    "fifteen" => 15,
    "sixteen" => 16,
    "seventeen" => 17,
    "eighteen" => 18,
    "nineteen" => 19
  }
  @tens %{
    "twenty" => 20,
    "thirty" => 30,
    "forty" => 40,
    "fifty" => 50,
    "sixty" => 60,
    "seventy" => 70,
    "eighty" => 80,
    "ninety" => 90
  }

  @numbers @units
           |> Map.merge(@teens)
           |> Map.merge(@tens)
           |> Map.merge(%{"no" => 0, "a" => 1, "an" => 1, "hundred" => 100})
  @unit_words Enum.join(Map.keys(@units), "|")
  @tens_words Enum.join(Map.keys(@tens), "|")

  @number "(?:\\d+|a|an|#{Enum.join(Map.keys(@teens), "|")}|#{@unit_words}|" <>
            "(?:#{@tens_words})(?:[- ](?:#{@unit_words}))?|hundred)"

  @coin "(?:#{@number})\\s+(?:coppers?|silvers?|gold)"
  @coin_re Regex.compile!("\\b#{@coin}\\b")
  @list_re Regex.compile!(
             "\\b(?:#{@coin}|no\\s+(?:coppers?|silvers?|gold))" <>
               "(?:,?\\s+(?:and\\s+)?(?:#{@coin}|no\\s+(?:coppers?|silvers?|gold)))+"
           )
  @part_re Regex.compile!("\\b(#{@number}|no)\\s+(coppers?|silvers?|gold)\\b")
  @copper %{"copper" => 1, "coppers" => 1, "silver" => 10, "silvers" => 10, "gold" => 500}

  @own_re Regex.compile!(
            "\\b(?:your\\s+(?:#{@coin}|purse|pouch|coins?)|" <>
              "you\\s+(?:still\\s+|now\\s+)?(?:have|hold|carry|keep|got)|" <>
              "you've\\s+got|left\\s+(?:with|in\\s+your))\\b"
          )

  @cues ~w(for costs cost charges charge price priced asks)
  @small_words ~w(a an the of and or to in on at with for)

  @spec coin_re() :: Regex.t()
  def coin_re, do: @coin_re

  @spec list_re() :: Regex.t()
  def list_re, do: @list_re

  @spec own_re() :: Regex.t()
  def own_re, do: @own_re

  @spec amounts(String.t()) :: [{String.t(), integer(), boolean()}]
  def amounts(text) do
    lists = spans(Regex.scan(@list_re, text, return: :index))
    singles = spans(Regex.scan(@coin_re, text, return: :index))

    for {start, stop} <- lists ++ Enum.reject(singles, &inside?(elem(&1, 0), lists)),
        phrase = binary_part(text, start, stop - start),
        do: {phrase, parts_copper(phrase), Regex.match?(@own_re, sentence_at(text, start))}
  end

  @spec spans([[{non_neg_integer(), non_neg_integer()}]]) ::
          [{non_neg_integer(), non_neg_integer()}]
  def spans(matches), do: Enum.map(matches, fn [{start, len} | _] -> {start, start + len} end)

  @spec inside?(non_neg_integer(), [{non_neg_integer(), non_neg_integer()}]) :: boolean()
  def inside?(position, lists),
    do: Enum.any?(lists, fn {start, stop} -> position >= start and position < stop end)

  @spec sentence_at(String.t(), non_neg_integer()) :: String.t()
  def sentence_at(text, position) do
    before = binary_part(text, 0, position)
    rest = binary_part(text, position, byte_size(text) - position)
    start = before |> String.split(~r/(?<=[.!?;])\s+/) |> List.last() |> byte_size()
    tail = rest |> String.split(~r/(?<=[.!?;])\s+/) |> hd()
    binary_part(before, byte_size(before) - start, start) <> tail
  end

  @spec parts_copper(String.t()) :: integer()
  def parts_copper(phrase) do
    @part_re
    |> Regex.scan(phrase)
    |> Enum.map(fn [_, n, denom] -> number(n) * @copper[denom] end)
    |> Enum.sum()
  end

  @spec guard_prices(String.t(), String.t(), [map()]) :: String.t()
  def guard_prices(line, _speaker, []) when is_binary(line), do: line

  def guard_prices(line, speaker, offers) when is_binary(line) and is_list(offers) do
    text = line |> String.downcase() |> String.replace(["’", "‘"], "'")

    text
    |> String.split(~r/[.!?;…\r\n]+/u, trim: true)
    |> Enum.find_value(line, &sentence_replacement(&1, speaker, offers))
  end

  def guard_prices(line, _speaker, _offers), do: line

  defp sentence_replacement(sentence, speaker, offers) do
    words = word_tokens(sentence)

    if Enum.any?(words, &(&1 in @cues)) do
      check_sentence({sentence, words}, speaker, offers)
    end
  end

  defp check_sentence({sentence, words}, speaker, offers) do
    found = for {phrase, copper, _own} <- amounts(sentence), do: {phrase, copper, false}
    matched = Enum.filter(offers, &offer_named?(words, &1))

    if found != [] and matched != [] and wrong_price?(found, matched, speaker) do
      build_replacement(matched, speaker)
    end
  end

  defp build_replacement(matched, speaker) do
    seller = replacement_seller(matched, speaker)
    items = for offer <- matched, offer_seller(offer, speaker) == seller, do: trade_item(offer)
    Trade.replacement(%{seller: seller, offer: nil, items: items})
  end

  defp wrong_price?([_single] = found, matched, speaker) do
    Enum.any?(matched, fn offer ->
      trade = %{seller: offer_seller(offer, speaker), offer: nil, items: [trade_item(offer)]}
      Trade.check_prices(found, trade) != []
    end)
  end

  defp wrong_price?(found, matched, speaker) do
    trade = %{seller: speaker, offer: nil, items: Enum.map(matched, &trade_item/1)}
    Trade.check_prices(found, trade) != []
  end

  defp replacement_seller(matched, speaker) do
    if Enum.any?(matched, &(offer_seller(&1, speaker) == speaker)),
      do: speaker,
      else: matched |> hd() |> offer_seller(speaker)
  end

  defp offer_seller(offer, speaker), do: offer["seller"] || speaker

  defp trade_item(offer),
    do: %{item: offer["name"] || offer["id"] || "", copper: offer["price_copper"]}

  defp offer_named?(sentence_words, offer) do
    name = word_tokens(offer["name"])
    keys = Enum.reject(name ++ word_tokens(offer["id"]), &(&1 in @small_words))
    full_name?(sentence_words, name) or Enum.any?(sentence_words, &(&1 in keys))
  end

  defp full_name?(_sentence, []), do: false

  defp full_name?(sentence, name) do
    String.contains?(
      " " <> Enum.join(sentence, " ") <> " ",
      " " <> Enum.join(name, " ") <> " "
    )
  end

  defp word_tokens(text) when is_binary(text) do
    ~r/[\p{L}\p{N}]+/u |> Regex.scan(String.downcase(text)) |> List.flatten()
  end

  defp word_tokens(_text), do: []

  defp number(word) do
    cond do
      word =~ ~r/^\d+$/ -> String.to_integer(word)
      Map.has_key?(@numbers, word) -> @numbers[word]
      true -> compound(word)
    end
  end

  defp compound(word) do
    case String.split(word, ~r/[-\s]/) do
      [tens, unit] -> Map.get(@tens, tens, 0) + Map.get(@units, unit, 0)
      _ -> 0
    end
  end
end
