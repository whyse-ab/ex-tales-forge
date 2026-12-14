defmodule TalesForge.Turn.Checks.ProseCheck.Goods do
  @moduledoc """
  The `:item` kind of `TalesForge.Turn.Checks.ProseCheck`: the prose hands the
  character goods ("hands you a loaf", "slides a mug of ale over to you",
  "ladles stew into a bowl in front of you") and the record has no item
  gain with that name. A turn that paid coins serves what it paid for, so
  the placing patterns count only on a turn with no payment. Pure.
  """

  # A phrase that names money: a coin word, or "two coppers".
  @coin_word_re ~r/\b(?:coins?|copper|silver|gold)\b|\b\w+\s+(?:coppers|silvers)\b/

  @give_re ~r/\b(?:hands|gives|passes|tosses|slides|offers)\s+you\s+(?:(?:a|an|the|some|your)\s+)?(?!(?:any|no|some|every)(?:thing|one|body)\b)([a-z' -]+?)(?:[.,;!]|\s+for\b|\s+and\b|$)/

  # "sliding a small wooden token across to you", "sets a fresh mug of ale
  # in front of you". Gentry's playtest session ead76238 on 2026-10-14.
  # "slides a mug of ale over to you": session c1b90ed0, turn 1 (#847).
  @place_re ~r/\b(?:slides?|sliding|sets?|setting|places?|placing|puts?|putting|pushes|pushing)\s+(?:a|an|the|some)\s+([a-z' -]+?)\s+(?:(?:across|over)(?:\s+the\s+[a-z]+)?\s+to|in\s+front\s+of|toward|towards)\s+you\b/

  # "ladles stew into a bowl in front of you" (#847).
  @ladle_re ~r/\bladl(?:es?|ing)\s+(?:(?:a|an|the|some)\s+)?([a-z' -]+?)\s+into\s+(?:a|an|the)\s+[a-z' -]+?\s+in\s+front\s+of\s+you\b/

  @doc "The `:item` mismatches between `prose` and the outcome `record`."
  @spec check(String.t(), map()) :: [%{kind: :item, detail: String.t()}]
  def check(prose, record) do
    gained = record |> get_in(["items", "gained"]) |> List.wrap() |> Enum.map(&item_words/1)
    paid? = (get_in(record, ["coins", "delta_copper"]) || 0) < 0

    for match <- handed(String.downcase(prose), paid?),
        phrase = String.trim(List.last(match)),
        phrase != "" and not coin_word?(phrase) and not Enum.any?(gained, &named?(phrase, &1)),
        do: %{kind: :item, detail: phrase}
  end

  # What the prose hands over. A paid turn's "slides the ale across to you"
  # is the purchase, so placing counts only when unpaid.
  defp handed(lower, true), do: Regex.scan(@give_re, lower)

  defp handed(lower, false),
    do: Enum.flat_map([@give_re, @place_re, @ladle_re], &Regex.scan(&1, lower))

  defp coin_word?(phrase), do: Regex.match?(@coin_word_re, phrase)

  defp item_words(item), do: String.downcase("#{item["name"]} #{item["id"]}")

  defp named?(phrase, words) do
    phrase
    |> String.split()
    |> Enum.any?(&(String.length(&1) > 2 and String.contains?(words, &1)))
  end
end
