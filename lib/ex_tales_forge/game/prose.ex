defmodule TalesForge.Game.Prose do
  @moduledoc """
  Plain story prose (issues #1214 and #1215).

  Removes Markdown emphasis marks (`**` and `__`) from story prose and removes
  a leading word-for-word copy of the player's own words from a character or GM
  reply. Prompts ask for plain prose and direct reactions; these functions are
  the safety net before prose is streamed, stored or read back.
  """

  alias TalesForge.Game.Prose.LeadingCopy

  @bold_star ~r/\*\*(?=\S)(.+?)(?<=\S)\*\*/
  @bold_under ~r/__(?=\S)(.+?)(?<=\S)__/

  @doc """
  Removes `**...**` and `__...__` Markdown emphasis marks from `text`.
  Leaves text with no marks and lone `*` unchanged.
  """
  @spec plain(String.t()) :: String.t()
  @spec plain(nil) :: nil
  def plain(nil), do: nil

  def plain(text) when is_binary(text),
    do: Enum.reduce([@bold_star, @bold_under], text, &Regex.replace(&1, &2, "\\1"))

  @doc "Removes a leading word-for-word copy of `player_words` from `reply`."
  defdelegate strip_leading_copy(reply, player_words), to: LeadingCopy, as: :strip

  @doc "Wraps a GM stream callback so each `{:text, prose}` event is cleaned before streaming."
  @spec wrap_stream((term() -> term()), map() | String.t() | nil) :: (term() -> term())
  def wrap_stream(on_text, player_words \\ nil),
    do: LeadingCopy.wrap_stream(on_text, &plain/1, player_words)

  @doc "Cleans the narrative of a `{:ok, gm_result}` reply."
  @spec clean_gm_result(term(), map() | String.t() | nil) :: term()
  def clean_gm_result(result, player_words \\ nil),
    do: LeadingCopy.clean_gm_result(result, &plain/1, player_words)
end
