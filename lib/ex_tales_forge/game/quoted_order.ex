defmodule TalesForge.Game.QuotedOrder do
  @moduledoc """
  Saying an order is ordering (decision 0007). Goods are the one exception
  to `TalesForge.Game.Quoted`: when the words outside the quotes name no
  goods, the quoted words name them. A line that only reports speech ("I
  say", "I tell her") stays talk.
  """

  alias TalesForge.Game.Quoted

  @marks ~r/["\x{201C}\x{201D}]/u
  @speech_tag ~r/\b(say|says|said|tell|tells|told|whisper|whispers|whispered|ask|asks|asked|shout|shouts|shouted|mutter|mutters|muttered|reply|replies|replied)\b/i
  @goods_verb ~r/\b(buy|buys|order|orders|have|has|take|takes|get|gets|purchase|purchases|sell|sells|pay|pays|offer|offers|want|wants|trade|trades)\b/i

  @doc """
  How to read `text` for goods: `Quoted.strip/1` when the words outside the
  quotes name goods (`named?`) or are only a speech tag with no goods verb;
  else the quote marks go and the quoted words count. Unquoted words win.

      iex> alias TalesForge.Game.QuotedOrder
      iex> ale? = &(&1 =~ "ale")
      iex> QuotedOrder.reader(~s("I will have the ale"), ale?).(~s("I will have the ale"))
      " I will have the ale "
      iex> QuotedOrder.reader(~s(I say "keep the ale"), ale?).(~s(I say "keep the ale"))
      "I say  "
  """
  @spec reader(String.t() | nil, (String.t() -> term())) :: (String.t() | nil -> String.t())
  def reader(text, named?) do
    outside = Quoted.strip(text)

    if named?.(outside) || speech_tag?(outside),
      do: &Quoted.strip/1,
      else: &Regex.replace(@marks, to_string(&1), " ")
  end

  @doc "The goods words of `text`: `text` read by `reader(text, named?)`."
  @spec words(String.t() | nil, (String.t() -> term())) :: String.t()
  def words(text, named?), do: reader(text, named?).(text)

  defp speech_tag?(words),
    do: Regex.match?(@speech_tag, words) and not Regex.match?(@goods_verb, words)
end
