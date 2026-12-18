defmodule TalesForge.Game.Chronicle.SayWords do
  @moduledoc """
  The spoken words and the listener of the `/say` text of a slash command
  (#1041, decision 0071). Pure.

  Two forms name the listener:

    * the prefix form `to <person>: <words>` or `to <person>, <words>`;
    * the suffix form `<words> to <person>`.

  The person is a person of the chronicle, by id, name or first name. With
  no such person, all the text is words, and the listener is nil.
  """

  alias TalesForge.Game.Chronicle.Facts

  @doc """
  The spoken words and the listener of the `/say` text `text`: `{words, who}`.
  The listener is nil when the text names no person of the chronicle.
  """
  @spec split([Facts.row()], String.t()) :: {String.t(), String.t() | nil}
  def split(rows, text) do
    text = String.trim(text)
    leading(rows, text) || addressed(rows, text) || {text, nil}
  end

  # The words and the person of "to <person>: <words>" or "to <person>, <words>".
  # The name is the text before the first colon or comma.
  defp leading(rows, text) do
    with [_, name, words] <- Regex.run(~r/^to\s+([^:,]+?)\s*[:,]\s*(.*)$/isu, text),
         person when is_binary(person) <- person(rows, key(name)) do
      {String.trim(words), person}
    else
      _words_only -> nil
    end
  end

  # The words and the person of "<words> to <person>", split at the last
  # "to", when the text after it names a person of the chronicle.
  defp addressed(rows, text) do
    with [_, words, word] <- Regex.run(~r/^(.+)\s+to\s+(\S.*)$/isu, text),
         person when is_binary(person) <- person(rows, String.downcase(String.trim(word))) do
      {String.trim(words), person}
    else
      _words_only -> nil
    end
  end

  # The name in lower case, with one space between its words.
  defp key(name), do: name |> String.downcase() |> String.split() |> Enum.join(" ")

  # The person that `word` names: its id, its name or its first name ("brenna").
  defp person(rows, word) do
    Enum.find(Facts.people(rows), fn id ->
      name = Facts.word(rows, id)
      word in [id, name, hd(String.split(name))]
    end)
  end
end
