defmodule TalesForge.Game.CharacterVoice do
  @moduledoc """
  The NPC Actor call (decision 0068). On a `/say` or `/ask` turn with one
  NPC as the listener, that NPC answers through its own call, in place of
  the GM call. The prompt has only this NPC's mind
  (`TalesForge.Characters.sheet/3`), the room as this NPC sees it,
  the recent talk between the character and this NPC, and the words or the
  lead of this turn. It has no sheet, stock, hooks, secrets or memories of
  another person.
  """

  alias TalesForge.Characters.Mind
  alias TalesForge.Game.CharacterVoice.MindStep.Errand
  alias TalesForge.Game.CharacterVoice.MindStep.Interjection
  alias TalesForge.Game.CharacterVoice.MindStep.Leave
  alias TalesForge.Game.CharacterVoice.PostureFacts
  alias TalesForge.Game.CharacterVoice.Speaker
  alias TalesForge.Game.CharacterVoice.Talk
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Names
  alias TalesForge.Game.Chronicle.Session
  alias TalesForge.Game.Context
  alias TalesForge.Game.Turn.State

  @doc """
  The NPC that answers the turn through the NPC Actor call, or nil: the
  listener of an addressed `/say`, or the NPC of an `/ask` that the engine
  did not refuse. `ask` is the turn's `Chronicle.Ask` or `Chronicle.Say`.
  """
  @spec character(map() | nil) :: String.t() | nil
  def character(%{npc: npc} = ask) when is_binary(npc), do: if(ask[:refused], do: nil, else: npc)
  def character(_ask), do: nil

  @doc """
  The NPC Actor messages for the NPC `npc` (its slug): the system template,
  then one user message. `context` is the turn's GM context
  (`TalesForge.Game.Prompt.build/1`).
  """
  @spec messages(State.t(), map(), String.t()) :: [%{role: String.t(), content: String.t()}]
  def messages(%State{session: session} = turn, context, npc) do
    rows = State.rows(turn)
    me = Session.id(session.id, npc) || npc
    player = Cast.player(session.id)

    user =
      [
        PostureFacts.sheet(context, npc, {rows, {me, player}}),
        Speaker.line(rows, me, {player, get_in(context, [:world_state, "character"])}),
        room(rows, me),
        Talk.section(session.id, me, player),
        Context.player_request_section(context),
        mind_tail(context, rows, me),
        TalesForge.Characters.wis_tell_section(context),
        Interjection.section(context),
        Speaker.this_turn(context.npc_hooks.ask, Names.shown(rows, me, player))
      ]
      |> Enum.reject(&(&1 in [nil, ""]))
      |> Enum.map_join("\n\n", &String.trim/1)

    [%{role: "system", content: system()}, %{role: "user", content: user}]
  end

  # The template, read at runtime: a release has priv in another place.
  defp system,
    do:
      File.read!(Path.join(:code.priv_dir(:ex_tales_forge), "prompts/character_voice_system.txt"))

  # `/look` from the NPC's place: the room, the people and the things, as
  # this NPC sees them.
  # The mind tail, plus the destination line when the character leaves now (#1250).
  defp mind_tail(%{mind_step: %{deltas: deltas} = step}, rows, me),
    do: Mind.tail(deltas) <> Leave.line(step) <> Errand.line(step, rows, me)

  defp mind_tail(_context, _rows, _me), do: nil

  defp room(rows, me) do
    {:ok, [], text} = Commands.Look.run(rows, me, [])
    "## The room as you see it\n" <> text
  end
end
