defmodule TalesForge.Game.CharacterVoice.Talk do
  @moduledoc """
  The recent talk of the character voice prompt (#1203, #1096): earlier words
  and replies between the player character and this character, grounded in
  stored replies only.
  """

  import Ecto.Query

  alias TalesForge.Game.Chronicle.Agreement
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo

  # The most earlier words the recent talk shows.
  @talk 3

  @heading "## Your recent talk with the character (already done)"

  @grounded "These replies are everything you have said to the character so far. " <>
              "If the character refers to someone or something you said earlier that is not in them, " <>
              "say you have not named it yet."

  @no_talk @heading <>
             "\nYou have said nothing to the character yet. " <>
             "If the character refers to someone or something you said earlier, " <>
             "say you have not named it yet."

  @spec section(String.t(), String.t(), String.t() | nil) :: String.t() | nil
  def section(_session_id, _me, nil), do: nil

  def section(session_id, me, player),
    do: join(text(load(session_id, me, player)), Agreement.prompt_line(session_id, me, player))

  defp join(talk, nil), do: talk
  defp join(talk, line), do: "#{talk}\n\n#{line}"

  # The stored words of `player` to `me` and the reply of the same turn, oldest first.
  defp load(session_id, me, player) do
    from(e in SessionEvent,
      join: t in Turn,
      on: t.game_session_id == e.game_session_id and t.turn_number == e.turn_number,
      where: e.game_session_id == ^session_id and e.kind == "chronicle.fact",
      where: fragment("?->>'fact'", e.payload) == "said",
      where: fragment("?->>'speaker'", e.payload) == ^player,
      where: fragment("?->>'listener'", e.payload) == ^me,
      order_by: [desc: e.turn_number],
      limit: @talk,
      select: {fragment("?->>'words'", e.payload), t.narrative}
    )
    |> Repo.all()
    |> Enum.reverse()
  end

  defp text([]), do: @no_talk

  defp text(talk) do
    lines = Enum.map_join(talk, "\n", &line/1)
    "#{@heading}\n#{lines}\n#{@grounded}"
  end

  defp line({words, reply}) when reply in [nil, ""],
    do: "- The character said: <<player_text>>#{words}<</player_text>>"

  defp line({words, reply}),
    do:
      "- The character said: <<player_text>>#{words}<</player_text>>\n  You replied: #{String.trim(reply)}"
end
