defmodule TalesForge.Game.Prompt do
  @moduledoc """
  Stage 5 of a turn: the GM context and the messages of the turn's call.
  Writes `prompt`: `context` and `messages`.

  On a `/say` or `/ask` turn with one NPC as the listener, the messages are
  the NPC Actor messages of that NPC (`TalesForge.Game.CharacterVoice`, decision
  0068), and `context.character_voice` is its slug. On all other turns they are
  the GM messages (`TalesForge.AI.Prompt.Assemble.gm_messages/3`), and
  `context.character_voice` is nil.
  """

  alias TalesForge.AI.Calls.Steps
  alias TalesForge.AI.Prompt.Assemble
  alias TalesForge.AI.Prompt.Files
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.CharacterVoice
  alias TalesForge.Game.CharacterVoice.MindStep
  alias TalesForge.Game.CharacterVoice.MindStep.Errand
  alias TalesForge.Game.CharacterVoice.MindStep.Interjection
  alias TalesForge.Game.CharacterVoice.MindStep.Leave
  alias TalesForge.Game.Chronicle.Ask
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Say
  alias TalesForge.Game.Chronicle.TerrainEvents
  alias TalesForge.Game.Context
  alias TalesForge.Game.Context.Clues
  alias TalesForge.Game.NarratedArrival
  alias TalesForge.Game.Rules.Actions
  alias TalesForge.Game.Rules.Progression
  alias TalesForge.Game.Turn.State

  @doc "Writes `prompt`."
  @spec build(State.t()) :: State.t()
  def build(%State{} = turn), do: Steps.time(:prompt, fn -> turn |> Ask.read() |> prompt() end)

  # The ask can book a refusal on the turn, so the turn comes from Ask.read/1.
  defp prompt({ask, %State{outcome: outcome, session: session} = turn}) do
    context =
      %{session | world_state: outcome.board.world}
      |> Context.build_gm_context(outcome.board.cast)
      |> Map.merge(turn_context(turn))
      |> put_given(:player_request, turn.opts[:gm_note])
      |> put_given(:clarify, turn.intent.clarify)
      |> put_npc_hooks(turn, ask)

    %{turn | prompt: %{context: context, messages: messages(turn, context)}}
    |> Leave.book()
    |> Errand.book()
  end

  defp messages(turn, %{character_voice: nil} = context),
    do: Assemble.gm_messages(context, gm_turn(turn), role: turn.role)

  defp messages(turn, %{character_voice: npc} = context),
    do: CharacterVoice.messages(turn, context, npc)

  # What this turn adds to the GM context: the move, the premise findings,
  # the rest growth, the combat exchange and the items of the turn.
  defp turn_context(%State{outcome: outcome, session: session} = turn) do
    %{
      moved_from: NarratedArrival.from(session.world_state, outcome.board.world),
      arrived: (session.world_state || %{})["arrived_npcs"],
      premise_findings: turn.premise.findings,
      rest_growth: rest_growth(outcome),
      combat: Map.get(outcome, :combat),
      surroundings: TerrainEvents.surroundings(session.id, outcome.board.world),
      clues: Clues.of_turn(turn)
    }
  end

  # What the turn adds to the GM prompt: the resolution, the action the GM
  # plays (with the player's quote), the handler and the turn number.
  defp gm_turn(%State{outcome: outcome} = turn) do
    %Files.GmTurn{
      mechanical: outcome.mechanical,
      player_action: gm_action(Map.get(outcome, :played) || turn.intent, turn.opts[:gm_quote]),
      handler: outcome.handler,
      turn_number: turn.number
    }
  end

  # On a long rest, the improvement attempts the rest resolved and the skills
  # that need reflection first, for the GM's "you wake and feel surer" /
  # "needs reflection" note; on any other turn, a physical skill that improved
  # right away, for the "a little surer at" note.
  defp rest_growth(%{handler: handler, mechanical: mechanical, board: board}) do
    cond do
      long_rest?(handler) ->
        %{
          attempts: mechanical.improvements || [],
          needs_reflection: Map.get(board, :needs_reflection, [])
        }

      Enum.any?(Map.get(board, :turn_growth, []), & &1["improved"]) ->
        %{attempts: board.turn_growth, now: true}

      true ->
        nil
    end
  end

  defp long_rest?(%{handler: "wait"} = handler),
    do: handler |> Actions.tick_delta() |> Progression.long_rest?()

  defp long_rest?(_handler), do: false

  # The GM note (a player request) or the question of an unclear turn
  # (`TalesForge.Game.Intent.Clarify`), when the turn has one.
  defp put_given(context, _key, nil), do: context
  defp put_given(context, key, value), do: Map.put(context, key, value)

  # The hooks and allowed moves of each present NPC for the player character,
  # from the chronicle (#899), and this turn's `/ask` (`Chronicle.Ask`) or
  # `/say` (`Chronicle.Say`, #964).
  # The NPC Actor is the NPC of the ask or the say.
  defp put_npc_hooks(context, %State{} = turn, ask) do
    hooks = Hooks.View.for_turn(turn, ask || Say.read(turn))
    npc = CharacterVoice.character(hooks.ask)

    Map.merge(context, %{
      npc_hooks: hooks,
      character_voice: npc,
      mind_step: Interjection.put(MindStep.for_turn(turn, hooks.ask, npc), turn)
    })
  end

  # INTENT_JEV=on: the GM's quote replaces overall_intent in the prompt only.
  defp gm_action(player_action, quote) when is_binary(quote) and quote != "",
    do: %PlayerAction{player_action | overall_intent: quote}

  defp gm_action(player_action, _quote), do: player_action
end
