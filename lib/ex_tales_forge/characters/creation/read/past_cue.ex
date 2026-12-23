defmodule TalesForge.Characters.Creation.Read.PastCue do
  @moduledoc """
  The one list of words that put a canon entry in the character's past
  ("ex-miner", "former miner", "used to be a miner"), shared by the exact read
  (`TalesForge.Characters.Creation.Read.Aliases`) and by what Jev may keep
  (`TalesForge.Characters.Creation.Read.Jev.Writes`). A past phrase counts only
  when it names the origin entry itself; "on the run from the Grey Consortium"
  names none.
  """

  # Regex sources: a cue, and the article that may follow it.
  @article ~S"(?:an?\s+)?"
  @cues [
    ~S"ex-",
    ~S"former\s+",
    ~S"retired\s+",
    ~S"once\s+" <> @article,
    ~S"used\s+to\s+be\s+" <> @article,
    ~S"past\s+as\s+" <> @article,
    ~S"worked\s+as\s+" <> @article
  ]
  @any Enum.join(@cues, "|")
  @ending Regex.compile!("(?<!\\p{L})(?:" <> @any <> ")$", "iu")
  @starting Regex.compile!("^(?:" <> @any <> ")", "iu")

  @doc """
  Where the cue that ends `before` (the text ahead of a named word) starts, or
  `nil` when the word has no cue right before it.

      iex> TalesForge.Characters.Creation.Read.PastCue.start_in("a surly ex-")
      {:ok, 8}
      iex> TalesForge.Characters.Creation.Read.PastCue.start_in("he worked as an ")
      {:ok, 3}
      iex> TalesForge.Characters.Creation.Read.PastCue.start_in("a surly ")
      nil
  """
  @spec start_in(String.t()) :: {:ok, non_neg_integer()} | nil
  def start_in(before) do
    case Regex.run(@ending, before, return: :index) do
      [{at, _len}] -> {:ok, at}
      nil -> nil
    end
  end

  @doc """
  True when `words`, the words that named an entry, open with a past cue.

      iex> TalesForge.Characters.Creation.Read.PastCue.starts?("used to be a miner")
      true
      iex> TalesForge.Characters.Creation.Read.PastCue.starts?("miner")
      false
  """
  @spec starts?(String.t()) :: boolean()
  def starts?(words), do: Regex.match?(@starting, words)
end
