defmodule TalesForgeWeb.CreationPrologue.Text do
  @moduledoc """
  The text work for `TalesForgeWeb.CreationPrologue`. It splits the body into
  beats and sentences, sets a steady reading pace and renders safe inline
  Markdown (`**bold**` and `*italic*` only).
  """

  @words_per_second 190 / 60
  @min_sentence 0.9
  @max_sentence 2.5
  @fade 0.75

  @doc "The fade time of one sentence, in seconds."
  @spec fade() :: float()
  def fade, do: @fade

  @doc """
  Splits a prologue body into beats. Each beat is a list of
  `{sentence_html, delay_seconds}` pairs. The delay starts at 0 for each beat.
  """
  @spec beats(String.t()) :: [[{Phoenix.HTML.safe(), float()}]]
  def beats(body) do
    body
    |> String.trim()
    |> String.split(~r/\n\s*\n/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&beat/1)
  end

  defp beat(paragraph) do
    paragraph
    |> split_sentences()
    |> Enum.map_reduce(0.0, fn sentence, at ->
      {{inline_markdown(sentence), Float.round(at, 2)}, at + sentence_seconds(sentence)}
    end)
    |> elem(0)
  end

  @doc "The reading time of one sentence, in seconds."
  @spec sentence_seconds(String.t()) :: float()
  def sentence_seconds(sentence) do
    words = sentence |> String.split(~r/\s+/, trim: true) |> length()
    (words / @words_per_second) |> max(@min_sentence) |> min(@max_sentence) |> Float.round(2)
  end

  # A sentence ends at . ! or ?, maybe followed by a closing quote or an
  # emphasis marker, and then white space.
  @sentence_end ~r/(?<=[.!?]|[.!?]["”’)]|[.!?]\*|[.!?]\*\*|[.!?]["”’]\*|[.!?]\*["”’]|[.!?]\*\*["”’]|[.!?]["”’]\*\*)\s+/u

  defp split_sentences(paragraph) do
    paragraph |> String.split(@sentence_end, trim: true) |> Enum.reject(&(&1 == ""))
  end

  @doc """
  Renders inline `**bold**` as `<strong>` and `*italic*` as `<em>`. The text is
  HTML-escaped first. A lone marker is removed.
  """
  @spec inline_markdown(String.t()) :: Phoenix.HTML.safe()
  def inline_markdown(text) do
    html =
      text
      |> Phoenix.HTML.html_escape()
      |> Phoenix.HTML.safe_to_string()
      |> then(&Regex.replace(~r/\*\*(?=\S)(.+?)(?<=\S)\*\*/u, &1, "<strong>\\1</strong>"))
      |> then(&Regex.replace(~r/\*(?=\S)(.+?)(?<=\S)\*/u, &1, "<em>\\1</em>"))
      |> String.replace("*", "")

    {:safe, html}
  end

  @doc """
  The letter for the boxed initial. It is decorative; the first beat keeps
  its first letter so a screen reader hears the full sentence.
  """
  @spec initial(String.t()) :: String.t()
  def initial(body) do
    case Regex.run(~r/^["'“*_]*(\p{L})/u, String.trim(body)) do
      [_, letter] -> String.upcase(letter)
      _ -> ""
    end
  end
end
