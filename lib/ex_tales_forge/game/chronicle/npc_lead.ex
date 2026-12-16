defmodule TalesForge.Game.Chronicle.NpcLead do
  @moduledoc """
  Offering a hook is an NPC move (#899, decisions 0025 and 0026). After the
  GM wrote the turn, Jev reads the turn's reply, as it reads an NPC offer
  line (`TalesForge.Game.Chronicle.Talk`), into the commands each present NPC
  can name. A command `offer_lead <hook>` goes to the engine as that NPC's
  move. When the engine accepts it, it books `hook.offered` (character,
  hook, NPC). Nothing is matched in the prose by code.
  """

  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Turn.State

  @doc "`turn` after the present NPCs' lead offers in its reply are booked."
  @spec follow(State.t()) :: State.t()
  def follow(%State{narration: {:ok, gm}, session: session} = turn) do
    player = Cast.player(session.id)
    present = get_in(turn.prompt.context, [:intent_context, "present_npcs"]) || []

    Enum.reduce(present, turn, fn slug, turn ->
      id = Session.id(session.id, slug) || slug

      if is_binary(id) and is_binary(player) and Hooks.known(State.rows(turn), id) != [],
        do: read(turn, gm.narrative, {id, player}),
        else: turn
    end)
  end

  def follow(%State{} = turn), do: turn

  # Books the lead the NPC offers, if Jev reads one, on the turn.
  defp read(%State{session: session} = turn, text, {npc, player}) do
    commands = Allowed.commands(State.rows(turn), npc, player)

    case adapter().read(text, commands, session_id: session.id) do
      {:ok, %{verb: "offer_lead", hook: hook}} when is_binary(hook) ->
        {_reply, turn} = State.book(turn, {:offer_lead, npc, player, String.trim(hook)})
        turn

      _other ->
        turn
    end
  end

  defp adapter,
    do:
      Application.get_env(:ex_tales_forge, :chronicle_talk, TalesForge.Game.Chronicle.Talk.Models)
end
