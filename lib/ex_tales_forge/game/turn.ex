defmodule TalesForge.Game.Gm do
  @moduledoc """
  Stage 6 of a turn: the GM narration, or the NPC Actor reply when
  `TalesForge.Game.Prompt.build/1` set `context.character_voice` (decision 0068).
  Both use the `gm` adapter with the turn's messages, and both write the
  reply to `narration`. It streams each text chunk to the
  `stream` adapter. Writes `narration`: `{:ok, gm_result}`. A failed GM call
  writes `narration`: `{:error, reason}` and also halts the turn with
  `{:failed, reason}`.

  On a clarify turn, a turn that booked no trade (#833) or a price question
  to a seller (#989), the GM text is held back, and the narration guard checks
  it before the player sees it (`TalesForge.Game.Checks.NarrationGuard.Step`).

  The steps after it in the turn: the lead offers of the present NPCs
  (`TalesForge.Game.Chronicle.Lead`), and the names that the player
  character hears (`TalesForge.Game.Chronicle.Introductions`, #1023). A seller's offer is not a turn
  step: the `/say` of a price question opens it on the chronicle (decision 0053).
  """

  alias TalesForge.AI.Calls.Steps
  alias TalesForge.AI.LLM.GmTurn
  alias TalesForge.Game.Checks.NarrationGuard
  alias TalesForge.Game.Prose
  alias TalesForge.Game.Turn.State

  @doc "Writes `narration`."
  @spec narrate(State.t()) :: State.t()
  def narrate(%State{adapters: adapters, session: session} = turn) do
    NarrationGuard.Step.narrate(turn, fn on_text ->
      Steps.time(step(turn), fn ->
        adapters.gm.(%GmTurn{
          messages: turn.prompt.messages,
          player_action: turn.intent,
          handler: turn.outcome.handler,
          turn_number: turn.number,
          opts:
            [session_id: session.id, on_text: Prose.wrap_stream(on_text, turn)] ++
              actor_opts(turn)
        })
        |> Prose.clean_gm_result(turn)
      end)
    end)
  end

  defp step(%State{prompt: %{context: %{character_voice: npc}}}) when is_binary(npc),
    do: :character_voice

  defp step(_turn), do: :gm

  # The NPC Actor reply has only the narrative (the lean reply).
  defp actor_opts(turn), do: if(step(turn) == :character_voice, do: [variant: :lean], else: [])
end

defmodule TalesForge.Game.Turn do
  @moduledoc """
  Runs a turn: two ordered lists of steps over one conn, a
  `%TalesForge.Game.Turn.State{}` struct (decision 0033), timed per step,
  then broadcast. The *decide* steps (premise check, rolls, place)
  decide what happens. The *describe* steps (prompt, GM
  narration, NPC lead, persist) tell it and store it. The board step is
  `TalesForge.Game.Resolution`; the Multi and the signals are
  `TalesForge.Game.Records.Persist`. Neither calls back into this module.

  The runner owns the skipping; no step checks for a halt. A halted conn
  skips the decide steps. A refused conn runs the describe steps, so the GM
  narrates the refusal in character. A failed conn skips them too. The
  premise check runs first, against the state before the turn. A claim that
  the state contradicts refuses the action: the turn rolls nothing, books
  nothing and costs no game time.

  Core runtime is 100% Ecto.
  """

  require Logger

  alias TalesForge.Characters
  alias TalesForge.Game.Checks.PremiseCheck

  alias TalesForge.AI.Calls.{Steps, Tags}

  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.PlayerAction

  alias TalesForge.AI.LLM
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Introductions
  alias TalesForge.Game.Chronicle.Lead
  alias TalesForge.Game.Gm
  alias TalesForge.Game.Intention
  alias TalesForge.Game.Outcome
  alias TalesForge.Game.Place
  alias TalesForge.Game.Prompt
  alias TalesForge.Game.Records.Persist
  alias TalesForge.Game.Resolution
  alias TalesForge.Game.Rolls
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions.PubSub, as: SessionPubSub
  alias TalesForge.Game.Turn.State
  alias TalesForge.Repo

  # The steps that decide what happens, then the steps that tell it and
  # store it.
  @decide [
    &PremiseCheck.Step.check/1,
    &Rolls.apply/1,
    &Place.settle/1
  ]

  @describe [
    &Rolls.refused/1,
    &Prompt.build/1,
    &Gm.narrate/1,
    &Lead.follow/1,
    &Introductions.follow/1,
    &Outcome.persist/1
  ]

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
            |> steps()
            |> State.result()
          end)

        Steps.record(steps, {session_id, turn_number}, Tags.for_world(session.world_state))
        finish(result, %{session_id: session_id, turn_number: turn_number, started: started})
    end
  end

  # The decide steps, then the describe steps. A halted conn skips the
  # decide steps; a failed conn also skips the describe steps.
  defp steps(turn) do
    turn
    |> run_steps(@decide, &State.halted?/1)
    |> run_steps(@describe, &match?({:failed, _}, &1.halted))
  end

  # Runs each step on the conn until `stop?` is true for it.
  defp run_steps(turn, steps, stop?) do
    Enum.reduce(steps, turn, fn step, turn ->
      if stop?.(turn), do: turn, else: step.(turn)
    end)
  end

  # `at` has the session id, the turn number and when the turn started.
  # The chronicle first gets the characters that joined since the last turn
  # (#920); the sheet's goods come from the chronicle.
  defp load(%GameSession{} = stored) do
    _started = Chronicle.run(stored.id, :start)
    stored |> Characters.put_sheets() |> Chronicle.Cast.put_goods()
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

    number = Persist.next_turn_number(session.id)
    turn = State.new({session, number}, {raw_action, board.player_action})

    %{
      world: world_board,
      events: events,
      sim: sim,
      improvements: improvements,
      training: training
    } =
      result =
      Resolution.resolve(%{board | character: character}, turn)

    Persist.persist(%Persist{
      session: session,
      world: world_board,
      number: number,
      raw_action: raw_action,
      ctx: %{
        handler: handler,
        mechanical: %{mechanical | improvements: improvements, training: training},
        gm_result: gm_result,
        events: events,
        sim: sim,
        intention: Intention.human(character["id"], nil),
        chronicle: {turn.chronicle, result.turn.facts},
        chronicle_seq: turn.chronicle_seq
      }
    })
  end
end
