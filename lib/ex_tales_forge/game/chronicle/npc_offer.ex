defmodule TalesForge.Game.Chronicle.NpcOffer do
  @moduledoc """
  Decision 0026 (#920): when the player speaks to a person here who sells
  goods, that person's offer goes through `TalesForge.Game.Chronicle.Talk.Npc.offer/3`.
  Jev reads the line into `/offer` and the engine checks it. Only a line
  that the engine accepts follows the narration; it opens the offer on the
  chronicle. The offer books its rows on the turn (`facts`); the turn writes
  them with its other facts (#930).
  """

  alias TalesForge.Game.Chronicle.NpcOffer.Line
  alias TalesForge.Game.Turn.State

  @doc "`turn` with the accepted offer line of the person the player speaks to, if any."
  @spec follow(State.t()) :: State.t()
  def follow(
        %State{narration: {:ok, gm}, intent: %{action: %{action_type: :speak, target: slug}}} =
          turn
      )
      when is_binary(slug) do
    {line, facts} = Line.of(turn, slug)
    turn = %{turn | facts: turn.facts ++ facts}

    if line,
      do: %{turn | narration: {:ok, %{gm | narrative: gm.narrative <> said(turn, slug, line)}}},
      else: turn
  end

  def follow(%State{} = turn), do: turn

  defp said(turn, slug, line) do
    name = if person = turn.cast[slug], do: person.name, else: slug
    "\n\n#{name}: \"#{line}\""
  end
end
