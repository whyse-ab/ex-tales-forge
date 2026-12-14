defmodule TalesForge.Game.Ledger.NpcOffer do
  @moduledoc """
  Decision 0026 (#920): when the player speaks to a person here who sells
  goods, that person's offer goes through `TalesForge.Game.Ledger.Talk.npc/3`.
  Jev reads the line into `/offer` and the engine checks it. Only a line
  that the engine accepts follows the narration; it opens the offer on the
  ledger.
  """

  alias TalesForge.Game.Ledger.Cast
  alias TalesForge.Game.Ledger.Talk
  alias TalesForge.Game.Turn.State

  @doc "`turn` with the accepted offer line of the person the player speaks to, if any."
  @spec follow(State.t()) :: State.t()
  def follow(
        %State{narration: {:ok, gm}, intent: %{action: %{action_type: :speak, target: slug}}} =
          turn
      )
      when is_binary(slug) do
    case line(turn.session.id, slug) do
      nil ->
        turn

      line ->
        %{turn | narration: {:ok, %{gm | narrative: gm.narrative <> said(turn, slug, line)}}}
    end
  end

  def follow(%State{} = turn), do: turn

  defp line(session_id, slug) do
    with seller when is_binary(seller) <- Cast.seller(session_id, slug),
         player when is_binary(player) <- Cast.player(session_id),
         %{line: line, outcome: {:ok, _offer}} <- Talk.npc(session_id, seller, player) do
      line
    else
      _no_offer -> nil
    end
  end

  defp said(turn, slug, line) do
    name = if person = turn.cast[slug], do: person.name, else: slug
    "\n\n#{name}: \"#{line}\""
  end
end
