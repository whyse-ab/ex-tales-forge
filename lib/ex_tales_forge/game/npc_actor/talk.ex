defmodule TalesForge.Game.NpcActor.Talk do
  @moduledoc """
  The recent talk of the NPC Actor prompt (#1203): the last words the
  character said to this NPC, from the `said` facts, each with the reply of
  this NPC, from the stored turns. Thus the NPC remembers what it said, also
  its own name. This turn's `/say` booked its `said` fact first, and
  "This turn" shows those words, so the recent talk leaves them out.
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Context.RecentTurns

  # The most earlier words the recent talk shows.
  @talk 3

  @doc """
  The section for the NPC `me` and the character `player` of the session
  `session_id`, or nil when they did not talk.
  """
  @spec section([map()], {String.t(), String.t() | nil, String.t()}, map() | nil) ::
          String.t() | nil
  def section(rows, {me, player, session_id}, ask) do
    for(
      %{"speaker" => ^player, "listener" => ^me, "words" => words} <- Facts.facts(rows, "said"),
      do: words
    )
    |> earlier(ask)
    |> Enum.take(-@talk)
    |> text(session_id)
  end

  defp earlier(words, %{words: _}), do: Enum.drop(words, -1)
  defp earlier(words, _ask), do: words

  defp text([], _session_id), do: nil

  defp text(words, session_id) do
    turns = RecentTurns.load(session_id)
    lines = Enum.map_join(words, "\n", &line(&1, reply(turns, &1)))
    "## Your recent talk with the character (already done)\n" <> lines
  end

  # The reply of the last stored turn whose player line has `words`, or nil.
  defp reply(turns, words) do
    turns
    |> Enum.filter(&String.contains?(&1.player || "", words))
    |> List.last(%{})
    |> Map.get(:reply)
  end

  defp line(words, reply) when is_binary(reply) and reply != "",
    do: line(words, nil) <> "\n  You replied: " <> String.trim(reply)

  defp line(words, _reply), do: "- The character said: <<player_text>>#{words}<</player_text>>"
end
