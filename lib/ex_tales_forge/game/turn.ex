defmodule TalesForge.Game.Gm do
  @moduledoc """
  Stage 6 of a turn: the GM narration. It starts after
  `TalesForge.Game.Reactions.react/1` and streams each text chunk to the
  `stream` adapter. Writes `narration`: `{:ok, gm_result}` or
  `{:error, reason}`.

  On a clarify turn or a turn that booked no trade (#833), the GM text is held back, and the narration guard checks
  it before the player sees it (`TalesForge.Game.Checks.NarrationGuard.Step`).

  When the player speaks to a person who sells goods, that person's checked
  offer follows the narration (decision 0026, #920).
  """

  alias TalesForge.AI.Calls.Steps
  alias TalesForge.AI.LLM.GmTurn
  alias TalesForge.Game.Checks.NarrationGuard
  alias TalesForge.Game.Ledger.NpcLead
  alias TalesForge.Game.Ledger.NpcOffer
  alias TalesForge.Game.Turn.State

  @doc "Writes `narration`."
  @spec narrate(State.t()) :: State.t()
  def narrate(%State{adapters: adapters, session: session} = turn) do
    turn
    |> NarrationGuard.Step.narrate(fn on_text ->
      Steps.time(:gm, fn ->
        adapters.gm.(%GmTurn{
          messages: turn.prompt.messages,
          player_action: turn.intent,
          handler: turn.outcome.handler,
          turn_number: turn.number,
          opts: [session_id: session.id, on_text: on_text]
        })
      end)
    end)
    |> NpcOffer.follow()
    |> NpcLead.follow()
  end
end

defmodule TalesForge.Game.Turn do
  @moduledoc """
  Runs a turn: one pipe over a `%TalesForge.Game.Turn.State{}` struct (premise,
  mechanics, NPCs, notice, prompt, GM, outcome; the stages are in
  `TalesForge.Game.Turn.State`), timed per step, then broadcast. The board step is
  `TalesForge.Game.Resolution`; the Multi and the signals are
  `TalesForge.Game.Records.Persist`. Neither calls back into this module.

  The premise check runs first, against the state
  before the turn. A claim that the state contradicts blocks the action: the
  turn rolls nothing, books nothing and costs no game time.

  Core runtime is 100% Ecto.
  """

  require Logger

  alias TalesForge.Characters
  alias TalesForge.Game.Checks.PremiseCheck

  alias TalesForge.AI.Calls.{Steps, Tags}

  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.PlayerAction

  alias TalesForge.AI.LLM
  alias TalesForge.Game.Gm
  alias TalesForge.Game.Intention
  alias TalesForge.Game.Ledger
  alias TalesForge.Game.Notice
  alias TalesForge.Game.Outcome
  alias TalesForge.Game.Place
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Reactions
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Resolution
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions.PubSub, as: SessionPubSub
  alias TalesForge.Game.Turn.State
  alias TalesForge.Repo

  @doc """
  Runs one turn. The main steps (rules, prompt build, GM call, persistence)
  are timed and recorded in `ai_calls` as `call_type` `function` rows
  (`TalesForge.AI.Calls.Steps`), whether the turn succeeds or fails.

  `player_action_map` is the encoded `PlayerAction` from the intent step.
  Returns `{:ok, payload}` once the turn is persisted and broadcast, or
  `{:error, reason}` (also broadcast as `:turn_failed`).

  A crash in a step (a raise, throw or exit) is logged with its stacktrace,
  broadcast as `:turn_failed` and recorded on the step's row, then re-raised
  so the Oban job records it. The job does not retry
  (`TalesForge.Workers.ProcessTurn`). Before this a crashed turn was
  silent: the job failed three times, nothing was logged or broadcast, and
  the player (or the playtest runner) waited until its timeout.

  `opts` (set only by the Jev intent path, `INTENT_JEV=on`):

    * `:gm_quote` — the text the GM gets as the action's `overall_intent`: the
      player's own words when the safety read was confidently benign, else a
      typed summary (`TalesForge.Game.Intent.PlayerQuote`). The rules still read
      `player_action_map`.
    * `:gm_note` — `"decline_nefarious"`: the GM declines the request in
      character (`TalesForge.Game.Context.player_request_section/1`).
    * `:founder` — the email of the signed-in founder who plays the turn. The
      turn row stores it for the work log. The GM prompt does not use it.

  Without them the GM prompt is byte-identical to before.
  """
  @spec run(String.t(), {String.t(), map()}, keyword()) :: {:ok, map()} | {:error, term()}
  def run(session_id, {raw_action, player_action_map}, opts \\ []) do
    started = System.monotonic_time(:millisecond)

    case Repo.get(GameSession, session_id) do
      nil ->
        {:error, :not_found}

      %GameSession{} = stored ->
        session = load(stored)
        turn_number = Persist.next_turn_number(session_id)

        {result, steps} =
          Steps.collect(fn ->
            {session, turn_number}
            |> State.new({raw_action, PlayerAction.decode(player_action_map)}, opts)
            |> PremiseCheck.Step.check()
            |> Rolls.apply()
            |> Reactions.react()
            |> Place.settle()
            |> Notice.select()
            |> Prompt.build()
            |> Gm.narrate()
            |> Outcome.persist()
            |> State.result()
          end)

        Steps.record(steps, {session_id, turn_number}, Tags.for_world(session.world_state))
        finish(result, %{session_id: session_id, turn_number: turn_number, started: started})
    end
  end

  # `at` has the session id, the turn number and when the turn started.
  # The ledger first gets the characters that joined since the last turn
  # (#920); the sheet's goods come from the ledger.
  defp load(%GameSession{} = stored) do
    _started = Ledger.run(stored.id, :start)
    stored |> Characters.put_sheets() |> Ledger.Cast.put_goods()
  end

  defp finish({:ok, payload}, %{
         session_id: session_id,
         turn_number: turn_number,
         started: started
       }) do
    elapsed = System.monotonic_time(:millisecond) - started

    Logger.info(
      "turn completed session=#{session_id} turn=#{turn_number} duration_ms=#{elapsed} llm_source=#{LLM.llm_source(LLM.provider())}"
    )

    SessionPubSub.broadcast(session_id, {:turn_completed, payload})
    {:ok, payload}
  end

  defp finish({:error, reason} = err, %{session_id: session_id}) do
    Logger.error("turn processor failed session=#{session_id} reason=#{inspect(reason)}")
    SessionPubSub.broadcast(session_id, {:turn_failed, SessionPubSub.failure_reason(reason)})
    err
  end

  defp finish({:crash, kind, reason, stacktrace}, %{
         session_id: session_id,
         turn_number: turn_number
       }) do
    Logger.error(
      "turn processor crashed session=#{session_id} turn=#{turn_number}\n" <>
        Exception.format(kind, reason, stacktrace)
    )

    SessionPubSub.broadcast(session_id, {:turn_failed, crash_reason(kind, reason)})
    :erlang.raise(kind, reason, stacktrace)
  end

  # What the player and the playtest run see: the kind of crash, no internals
  # (the log has the details).
  defp crash_reason(:error, reason) do
    "crashed: " <> inspect(Exception.normalize(:error, reason, []).__struct__)
  end

  defp crash_reason(kind, _reason), do: "crashed: #{kind}"

  @doc false
  @spec simulate!(Resolution.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def simulate!(
        %Resolution{session: session, handler: handler, mechanical: mechanical} = board,
        raw_action
      ) do
    gm_result = %GMReply{narrative: "ok"}

    character = Map.get(session.world_state || %{}, "character", %{})

    %{
      world: world_board,
      events: events,
      sim: sim,
      improvements: improvements,
      training: training
    } =
      Resolution.resolve(%{board | character: character})

    Persist.persist(%Persist{
      session: session,
      world: world_board,
      number: Persist.next_turn_number(session.id),
      raw_action: raw_action,
      ctx: %{
        handler: handler,
        mechanical: %{mechanical | improvements: improvements, training: training},
        gm_result: gm_result,
        events: events,
        sim: sim,
        intention: Intention.human(character["id"], nil)
      }
    })
  end
end
