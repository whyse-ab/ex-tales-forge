defmodule TalesForge.Game.Quoted do
  @moduledoc """
  Quoted speech is talk, not the player's action: the words that name a
  fight or an item are the ones outside the quotes.

  Goods are the one exception (`reader/2`, decision 0007): saying an order is
  ordering. When the words outside the quotes name no goods, the quoted words
  name them. A line that only reports speech ("I say", "I tell her") stays talk.

      iex> TalesForge.Game.Quoted.strip(~s(I buy the stew and say "keep the ale"))
      "I buy the stew and say  "
  """

  @speech ~r/"[^"]*"|\x{201C}[^\x{201D}]*\x{201D}/u
  @marks ~r/["\x{201C}\x{201D}]/u
  @speech_tag ~r/\b(say|says|said|tell|tells|told|whisper|whispers|whispered|ask|asks|asked|shout|shouts|shouted|mutter|mutters|muttered|reply|replies|replied)\b/i
  @goods_verb ~r/\b(buy|buys|order|orders|have|has|take|takes|get|gets|purchase|purchases|sell|sells|pay|pays|offer|offers|want|wants|trade|trades)\b/i

  @doc "`text` with its quoted speech replaced by a space."
  @spec strip(String.t() | nil) :: String.t()
  def strip(text), do: Regex.replace(@speech, to_string(text), " ")

  @doc """
  How to read `text` for goods: `strip/1` when the words outside the quotes
  name goods (`named?`) or are only a speech tag with no goods verb; else
  the quote marks go and the quoted words count. Unquoted words win.

      iex> alias TalesForge.Game.Quoted
      iex> ale? = &(&1 =~ "ale")
      iex> Quoted.reader(~s("I will have the ale"), ale?).(~s("I will have the ale"))
      " I will have the ale "
      iex> Quoted.reader(~s(I say "keep the ale"), ale?).(~s(I say "keep the ale"))
      "I say  "
  """
  @spec reader(String.t() | nil, (String.t() -> term())) :: (String.t() | nil -> String.t())
  def reader(text, named?) do
    outside = strip(text)

    if named?.(outside) || speech_tag?(outside),
      do: &strip/1,
      else: &Regex.replace(@marks, to_string(&1), " ")
  end

  defp speech_tag?(words),
    do: Regex.match?(@speech_tag, words) and not Regex.match?(@goods_verb, words)
end
