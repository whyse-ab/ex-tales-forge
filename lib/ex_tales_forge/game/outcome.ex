defmodule TalesForge.Game.Reactions do
  @moduledoc """
  Stage 4 of a turn: the NPC reactions (prototype, `NPC_REACTIONS=on` or
  `WORLD_AGENTS=on`), before the GM call. Each reaction is a `{:feel, mood}`
  Intention that this stage applies, so the moods carry over on the NPCs'
  characters in the turn's cast (`runtime["reaction"]`); this turn's reactions go to the per-turn prompt.
  The reactions come from the `npc` adapter (the Jev call and its 600 ms
  timeout).

  With `NPC_DIALOGUE_MEMORY=on` the premise check runs before this stage, so
  the NPCs get its findings. Writes `npcs`, the board of `outcome` and
  `premise.findings`.
  """

  alias TalesForge.AI.Calls.Steps
  alias TalesForge.Characters.Reactions, as: CharacterReactions
  alias TalesForge.Game.Intention.Apply
  alias TalesForge.Game.Turn.State

  @doc "Writes `npcs.reactions` and `premise.findings`."
  @spec react(State.t()) :: State.t()
  def react(%State{outcome: %{board: board} = outcome} = turn) do
    findings = turn.premise.first
    {reactions, board} = reactions(turn, board, findings)

    %{
      turn
      | outcome: %{outcome | board: board},
        npcs: %{reactions: reactions},
        premise: %{turn.premise | findings: findings}
    }
  end

  defp reactions(turn, board, findings) do
    if enabled?(turn) do
      Steps.time(:npc_reactions, fn ->
        reactions =
          turn.adapters.npc.(%CharacterReactions.Moment{
            session_id: turn.session.id,
            world: board.world,
            cast: board.cast,
            turn_number: turn.number,
            raw_action: turn.raw_action,
            mechanical: turn.outcome.mechanical,
            findings: findings
          })

        cast = Apply.feel(board.cast, CharacterReactions.intentions(reactions))
        {reactions, Map.put(board, :cast, cast)}
      end)
    else
      {[], board}
    end
  end

  defp enabled?(turn),
    do:
      (State.flag?(turn, :npc_reactions) or State.flag?(turn, :world_agents)) and
        CharacterReactions.configured?()
end

defmodule TalesForge.Game.Outcome do
  @moduledoc """
  Stage 7 of a turn: the checks on the narration and the persistence.

    * `TURN_STATE_FROM_MECHANICS=on` or `TURN_APPLY_OUTCOMES=on`: the prose post-check. Each mismatch
      between the GM prose and the outcome record is logged and stored as a
      `turn.prose_mismatch` event. There is no GM re-run.
    * On an unclear turn (`TalesForge.Game.Intent.Clarify`), where nothing moves,
      it also runs for `:paid` and `:item`, with no flag.
    * On a turn with no trade and no gift (no coin change and no item
      gained), it also runs for `:item`, with no flag: goods the prose
      hands over are logged with the turn number (#847). Log only.
    * Always: the post-check also runs for the `:wound` kind
      alone. Each hit or blood in the prose that the exchange does not have
      is logged and stored as a `turn.prose_mismatch` event.
    * `NPC_DIALOGUE_MEMORY=on`: the server (never the GM) writes the lines
      that the NPCs spoke, and the repetition guard counts each repeat.
    * Always: the outcome record goes to the turn as a `turn.outcome` event.
      `TURN_OUTCOME_IN_PROMPT=on` also puts it in the GM prompt.
    * The spent gestures the GM used anyway are logged.
    * After a stored turn, the hooks that the narration names are recorded as
      told to the character (`TalesForge.Game.HooksTold`, #899).

  The `store` adapter persists the turn. Writes `result`. A turn with a
  failed GM call passes through.
  """

  require Logger

  alias TalesForge.AI.Calls.{Steps, Tags}
  alias TalesForge.Characters.Memory.Dialogue
  alias TalesForge.Game.Checks.Gestures
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Checks.ProseCheck
  alias TalesForge.Game.HooksTold
  alias TalesForge.Game.NarratedArrival
  alias TalesForge.Game.OutcomeRecord
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Turn.State
  alias TalesForge.World, as: WorldAgents
  alias TalesForge.World.Extract

  @doc "Writes `result`."
  @spec persist(State.t()) :: State.t()
  def persist(%State{narration: {:ok, gm_result}} = turn) do
    %{board: booked, handler: handler, mechanical: mechanical} = turn.outcome
    {board, checks} = checked(turn, booked, gm_result.narrative)
    log_gestures(turn, gm_result.narrative)

    result =
      Steps.time(:persist, fn ->
        write(turn, board, %{
          handler: handler,
          mechanical: mechanical,
          gm_result: gm_result,
          gm_prompt: turn.prompt.messages,
          events: turn_events(turn, board, checks)
        })
      end)

    commit_agents(result, turn, board)
    HooksTold.after_turn(result, turn)
    %{turn | result: result}
  end

  def persist(%State{} = turn), do: turn

  # The prose check's mismatches and the NPC memory step's repeats, with the
  # board after the memory step.
  defp checked(turn, booked, narrative) do
    # The prose check reads the GM's own text, also when the guard replaced it.
    mismatches = prose_check(turn, turn.gm_text || narrative, booked)
    {board, repeats} = npc_memory(turn, booked, narrative)
    {board, List.wrap(mismatches) ++ List.wrap(repeats)}
  end

  defp log_gestures(turn, narrative) do
    Gestures.log_repeats(narrative, Map.get(turn.prompt.context, :recent_gestures),
      session: turn.session.id,
      turn: turn.number
    )
  end

  # The events of the turn: the board's, the premise findings, the outcome
  # record's and the prose and repeat checks.
  defp turn_events(turn, board, checks) do
    board.events ++
      PremiseCheck.Step.events(turn.premise.findings, board.world) ++
      Enum.map(List.wrap(board[:outcome]), &OutcomeRecord.event/1) ++ checks
  end

  # The store adapter's write: the world of the board.
  defp write(%State{} = turn, board, ctx) do
    turn.adapters.store.(%Persist{
      session: turn.session,
      world: NarratedArrival.mark(board.world, turn.session.world_state),
      number: turn.number,
      raw_action: turn.history_action,
      ctx:
        Map.merge(ctx, %{
          sim: board.sim,
          cast: board.cast,
          founder: turn.opts[:founder],
          intention: turn.intention
        })
    })
  end

  defp prose_check(turn, narrative, board) do
    record = Map.get(board, :outcome)

    state? =
      State.flag?(turn, :turn_state_from_mechanics) or State.flag?(turn, :turn_apply_outcomes)

    # The kinds that count with no flag: an unclear turn, or no trade and no gift.
    kinds = ProseCheck.unflagged(turn.intent.clarify, record)

    if record do
      mismatches =
        narrative
        |> ProseCheck.check(record)
        |> Enum.filter(&(state? or &1.kind in kinds))

      if mismatches != [],
        do:
          Logger.warning(
            "prose mismatch session=#{turn.session.id} turn=#{turn.number} count=#{length(mismatches)} " <>
              "kinds=#{inspect(Enum.map(mismatches, & &1.kind))} details=#{inspect(Enum.map(mismatches, & &1.detail))}"
          )

      ProseCheck.event(mismatches, record)
    end
  end

  defp npc_memory(turn, board, narrative) do
    if State.flag?(turn, :npc_dialogue_memory) do
      npcs = Dialogue.present_npcs(turn.prompt.context.intent_context)

      {memory, repeats} =
        Dialogue.put(
          board.world["npc_memory"] || %{},
          Dialogue.lines(narrative, npcs)
        )

      if repeats != [],
        do:
          Logger.warning(
            "npc repeat session=#{turn.session.id} turn=#{turn.number} count=#{length(repeats)} " <>
              "npcs=#{inspect(Enum.map(repeats, &elem(&1, 0)))}"
          )

      world = Map.put(board.world, "npc_memory", memory)

      {%{board | world: world},
       Dialogue.event(repeats, world["world_tick"] || 0, world["location_id"])}
    else
      {board, nil}
    end
  end

  defp commit_agents({:ok, _}, %State{outcome: %{agents: agents}} = turn, board)
       when agents != [] do
    {:ok, gm_result} = turn.narration
    WorldAgents.commit(turn.session.id, [], turn.npcs.reactions)

    Extract.run_async(%Extract.Job{
      session_id: turn.session.id,
      turn_number: turn.number,
      raw_action: turn.history_action,
      narrative: gm_result.narrative,
      agents: agents,
      tags: Tags.for_world(board.world)
    })
  end

  defp commit_agents(_result, _turn, _board), do: :ok
end
