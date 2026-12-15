defmodule TalesForge.Game.Chronicle.NpcOffer.Line do
  @moduledoc """
  The offer line of the person the player speaks to
  (`TalesForge.Game.Chronicle.NpcOffer`, #930). It gives the accepted line, or
  nil, and the rows the offer adds to the turn, refused tries included.
  """

  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Turn.State

  @doc "The accepted line, if any, and the rows the offer adds to the turn."
  @spec of(State.t(), String.t()) :: {String.t() | nil, [map()]}
  def of(%State{session: session} = turn, slug) do
    with seller when is_binary(seller) <- Cast.seller(session.id, slug),
         player when is_binary(player) <- Cast.player(session.id),
         %{line: line, outcome: outcome, facts: facts} <-
           Talk.Npc.offer({session.id, State.rows(turn)}, seller, player) do
      {accepted(outcome, line), facts}
    else
      _no_offer -> {nil, []}
    end
  end

  defp accepted({:ok, _offer}, line), do: line
  defp accepted(_refused_or_speech, _line), do: nil
end
