defmodule TalesForge.Game.Chronicle.Introductions do
  @moduledoc """
  A name is a fact (#1023, decision 0065). After the GM wrote the turn, Jev
  reads the turn's reply for a name that the player character hears: a
  person gives their own name, or someone names another person. The
  options are the names of the people that the character does not know yet
  (`TalesForge.Game.Chronicle.Names.strangers/2`) who are at the place of
  the character (#1203): a name of an absent person books nothing. When Jev picks one, the
  engine books `knows` (`{:know, character, person}`). Code matches no name
  in the prose, as in `TalesForge.Game.Chronicle.NpcLead`.
  """

  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Turn.State

  @doc "`turn` after the name that the player character hears in its reply is booked as `knows`."
  @spec follow(State.t()) :: State.t()
  def follow(%State{narration: {:ok, gm}, session: session} = turn) do
    case Cast.player(session.id) do
      nil -> turn
      player -> book(turn, player, heard(turn, player, gm.narrative))
    end
  end

  def follow(%State{} = turn), do: turn

  # The id of the stranger whose name Jev reads in `text`, or nil.
  defp heard(%State{session: session} = turn, player, text) do
    rows = State.rows(turn)
    here = Map.take(Names.strangers(rows, player), Facts.perceived(rows, player).people)
    ids = Map.new(here, fn {id, s} -> {s["name"], id} end)

    case ids != %{} && adapter().introduced(text, Map.keys(ids), session_id: session.id) do
      {:ok, name} -> ids[name]
      _none -> nil
    end
  end

  defp book(turn, _player, nil), do: turn

  defp book(turn, player, person) do
    {_reply, turn} = State.book(turn, {:know, player, person})
    turn
  end

  defp adapter,
    do:
      Application.get_env(:ex_tales_forge, :chronicle_talk, TalesForge.Game.Chronicle.Talk.Models)
end
