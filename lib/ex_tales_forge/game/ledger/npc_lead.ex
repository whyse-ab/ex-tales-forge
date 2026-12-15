defmodule TalesForge.Game.Ledger.NpcLead do
  @moduledoc """
  Offering a hook is an NPC move (#899, decisions 0025 and 0026). After the
  GM wrote the turn, Jev reads the turn's reply, as it reads an NPC offer
  line (`TalesForge.Game.Ledger.Talk`), into the commands each present NPC
  can name. A command `offer_lead <hook>` goes to the engine as that NPC's
  move. When the engine accepts it, it books `hook.offered` (character,
  hook, NPC). Nothing is matched in the prose by code.
  """

  alias TalesForge.Game.Ledger
  alias TalesForge.Game.Ledger.Allowed
  alias TalesForge.Game.Ledger.Cast
  alias TalesForge.Game.Ledger.Hooks
  alias TalesForge.Game.Ledger.Session
  alias TalesForge.Game.Turn.State

  @doc "`turn` after the present NPCs' lead offers in its reply are booked."
  @spec follow(State.t()) :: State.t()
  def follow(%State{narration: {:ok, gm}, session: session} = turn) do
    rows = Ledger.load(session.id)
    player = Cast.player(session.id)
    present = get_in(turn.prompt.context, [:intent_context, "present_npcs"]) || []

    for slug <- present,
        id = Session.id(session.id, slug) || slug,
        is_binary(id) and is_binary(player),
        Hooks.known(rows, id) != [] do
      read(session.id, gm.narrative, {id, player})
    end

    turn
  end

  def follow(%State{} = turn), do: turn

  defp read(session_id, text, {npc, player}) do
    commands = Allowed.commands(Ledger.load(session_id), npc, player)

    case adapter().read(text, commands, session_id: session_id) do
      {:ok, "offer_lead " <> hook} ->
        Ledger.run(session_id, {:offer_lead, npc, player, String.trim(hook)})

      _other ->
        :ok
    end
  end

  defp adapter,
    do: Application.get_env(:ex_tales_forge, :ledger_talk, TalesForge.Game.Ledger.Talk.Models)
end
