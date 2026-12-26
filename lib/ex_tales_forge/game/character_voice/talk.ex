defmodule TalesForge.Game.CharacterVoice.Talk do
  @moduledoc """
  The recent talk of the NPC Actor prompt (#1203): the last words the
  character said to this NPC, each with the reply of the turn that booked
  them. A `said` fact keeps its turn number, so the reply is always the
  reply of this NPC to these words. Thus the NPC remembers what it said,
  also its own name. This turn's words are not stored yet, and
  "This turn" shows them.
  """

  import Ecto.Query

  alias TalesForge.Game.Chronicle.Agreement
  alias TalesForge.Game.Schemas.SessionEvent
  alias TalesForge.Game.Schemas.Turn
  alias TalesForge.Repo

  # The most earlier words the recent talk shows.
  @talk 3

  @doc """
  The section for the NPC `me` and the character `player` of the session
  `session_id`, or nil when they did not talk.
  """
  @spec section(String.t(), String.t(), String.t() | nil) :: String.t() | nil
  def section(_session_id, _me, nil), do: nil

  def section(session_id, me, player),
    do: join(text(load(session_id, me, player)), Agreement.prompt_line(session_id, me, player))

  defp join(nil, nil), do: nil
  defp join(talk, nil), do: talk
  defp join(nil, line), do: line
  defp join(talk, line), do: talk <> "\n\n" <> line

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

  defp text([]), do: nil

  defp text(talk) do
    lines = Enum.map_join(talk, "\n", fn {words, reply} -> line(words, reply) end)
    "## Your recent talk with the character (already done)\n" <> lines
  end

  defp line(words, reply) do
    said = "- The character said: <<player_text>>#{words}<</player_text>>"
    if reply in [nil, ""], do: said, else: said <> "\n  You replied: " <> String.trim(reply)
  end
end
