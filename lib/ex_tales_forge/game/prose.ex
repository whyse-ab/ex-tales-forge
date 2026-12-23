defmodule TalesForge.Game.Prose do
  @moduledoc """
  Plain story prose (issue #1214).

  Removes Markdown emphasis marks (`**` and `__`) from finished story prose
  and keeps the words. Prompts ask for plain prose; this function is the
  safety net before prose is streamed, stored or read back.
  """

  @bold_star ~r/\*\*(?=\S)(.+?)(?<=\S)\*\*/
  @bold_under ~r/__(?=\S)(.+?)(?<=\S)__/

  @doc """
  Removes `**...**` and `__...__` Markdown emphasis marks from `text`.
  Leaves text with no marks and lone `*` unchanged.
  """
  @spec plain(String.t()) :: String.t()
  @spec plain(nil) :: nil
  def plain(nil), do: nil

  def plain(text) when is_binary(text) do
    text
    |> then(&Regex.replace(@bold_star, &1, "\\1"))
    |> then(&Regex.replace(@bold_under, &1, "\\1"))
  end

  @doc "Wraps a GM stream callback so each `{:text, prose}` chunk is cleaned before streaming."
  @spec wrap_stream((term() -> term())) :: (term() -> term())
  def wrap_stream(on_text) do
    fn
      {:text, text} -> on_text.({:text, plain(text)})
      other -> on_text.(other)
    end
  end

  @doc "Cleans the narrative of a `{:ok, gm_result}` reply."
  @spec clean_gm_result(term()) :: term()
  def clean_gm_result({:ok, %{narrative: narrative} = gm_result}),
    do: {:ok, %{gm_result | narrative: plain(narrative)}}

  def clean_gm_result(other), do: other
end
