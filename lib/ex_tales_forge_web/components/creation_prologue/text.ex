defmodule TalesForgeWeb.CreationPrologue.Text do
  @moduledoc """
  The text work for `TalesForgeWeb.CreationPrologue`. It splits the body into
  beats and renders safe inline Markdown (`**bold**` and `*italic*` only).
  """

  @doc "Splits a prologue body into beats. Each beat is one paragraph of safe HTML."
  @spec beats(String.t()) :: [Phoenix.HTML.safe()]
  def beats(body) do
    body
    |> String.trim()
    |> String.split(~r/\n\s*\n/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&inline_markdown/1)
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
end
