defmodule TalesForge.Game.Outcome do
  @moduledoc """
  Stage 7 of a turn: the checks on the narration and the persistence.

    * Always: the prose post-check runs for the `:wound` kind. Each hit or
      blood in the prose that the exchange does not have is logged and
      stored as a `turn.prose_mismatch` event. There is no GM re-run.
    * On an unclear turn (`TalesForge.Game.Intent.Clarify`), where nothing moves,
      it also runs for `:paid` and `:item`.
    * On a turn with no trade and no gift (no coin change and no item
      gained), it also runs for `:item`: goods the prose hands over are
      logged with the turn number (#847). Log only.
    * Always: the outcome record goes to the turn as a `turn.outcome` event.
      `TURN_OUTCOME_IN_PROMPT=on` also puts it in the GM prompt.
    * The spent gestures the GM used anyway are logged.

  The `store` adapter persists the turn. Writes `result`. A turn with a
  failed GM call halts before this stage (`TalesForge.Game.Turn.State`).
  """

  require Logger

  alias TalesForge.AI.Calls.Steps
  alias TalesForge.Game.Checks.Gestures
  alias TalesForge.Game.Checks.PremiseCheck
  alias TalesForge.Game.Checks.ProseCheck
  alias TalesForge.Game.NarratedArrival
  alias TalesForge.Game.OutcomeRecord
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Turn.State

  @doc "Writes `result`."
  @spec persist(State.t()) :: State.t()
  def persist(%State{narration: {:ok, gm_result}} = turn) do
    %{board: booked, handler: handler, mechanical: mechanical} = turn.outcome
    # The prose check reads the GM's own text, also when the guard replaced it.
    checks = List.wrap(prose_check(turn, turn.gm_text || gm_result.narrative, booked))
    log_gestures(turn, gm_result.narrative)

    result =
      Steps.time(:persist, fn ->
        write(turn, booked, %{
          handler: handler,
          mechanical: mechanical,
          gm_result: gm_result,
          gm_prompt: turn.prompt.messages,
          events: turn_events(turn, booked, checks)
        })
      end)

    %{turn | result: result}
  end

  defp log_gestures(turn, narrative) do
    Gestures.log_repeats(narrative, Map.get(turn.prompt.context, :recent_gestures),
      session: turn.session.id,
      turn: turn.number
    )
  end

  # The events of the turn: the board's, the premise findings, the outcome
  # record's and the prose check.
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
      raw_action: turn.raw_action,
      ctx:
        Map.merge(ctx, %{
          sim: board.sim,
          cast: board.cast,
          founder: turn.opts[:founder],
          intention: turn.intention,
          chronicle: {turn.chronicle, turn.facts},
          chronicle_seq: turn.chronicle_seq
        })
    })
  end

  defp prose_check(turn, narrative, board) do
    record = Map.get(board, :outcome)

    # The kinds that count: the wound, and more on an unclear turn or a turn
    # with no trade and no gift.
    kinds = ProseCheck.unflagged(turn.intent.clarify, record)

    if record do
      mismatches =
        narrative
        |> ProseCheck.check(record)
        |> Enum.filter(&(&1.kind in kinds))

      if mismatches != [],
        do:
          Logger.warning(
            "prose mismatch session=#{turn.session.id} turn=#{turn.number} count=#{length(mismatches)} " <>
              "kinds=#{inspect(Enum.map(mismatches, & &1.kind))} details=#{inspect(Enum.map(mismatches, & &1.detail))}"
          )

      ProseCheck.event(mismatches, record)
    end
  end
end
